// Covers the capture-input settings added for the Deepgram live feed:
//   - SettingsService.normalizeMicGain clamps into the supported band so a
//     stray value from prefs can never drive the PCM shaper out of range;
//   - DeepgramLiveService.applyPcm16Gain scales a little-endian PCM16 chunk,
//     CLAMPING at full scale (a wrapped sample is an audible click that
//     wrecks recognition) and passing silence through untouched;
//   - SettingsSpeechSection.gainLabel reads the way a sound operator thinks
//     (dB relative to unity), which is what the settings row shows.

import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:rhema/services/deepgram_live_service.dart';
import 'package:rhema/services/settings_service.dart';
import 'package:rhema/widgets/settings/settings_speech_section.dart';

/// Builds a PCM16 chunk from signed sample values.
Uint8List _pcm(List<int> samples) {
  final out = Uint8List(samples.length * 2);
  for (var i = 0; i < samples.length; i++) {
    final value = samples[i] & 0xFFFF;
    out[i * 2] = value & 0xFF;
    out[i * 2 + 1] = (value >> 8) & 0xFF;
  }
  return out;
}

List<int> _samples(Uint8List pcm) {
  final out = <int>[];
  for (var i = 0; i + 1 < pcm.length; i += 2) {
    var sample = pcm[i] | (pcm[i + 1] << 8);
    if (sample >= 32768) sample -= 65536;
    out.add(sample);
  }
  return out;
}

void main() {
  group('normalizeMicGain', () {
    test('keeps in-band values untouched', () {
      expect(SettingsService.normalizeMicGain(1.0), 1.0);
      expect(SettingsService.normalizeMicGain(2.5), 2.5);
    });

    test('clamps to the supported band', () {
      expect(SettingsService.normalizeMicGain(0.0), SettingsService.minMicGain);
      expect(SettingsService.normalizeMicGain(99), SettingsService.maxMicGain);
      expect(
        SettingsService.normalizeMicGain(-3),
        SettingsService.minMicGain,
      );
    });

    test('falls back to unity for NaN', () {
      expect(
        SettingsService.normalizeMicGain(double.nan),
        SettingsService.defaultMicGain,
      );
    });
  });

  group('applyPcm16Gain', () {
    test('unity gain is a sample-for-sample pass-through', () {
      final input = _pcm([0, 1000, -1000, 32767, -32768]);
      expect(_samples(DeepgramLiveService.applyPcm16Gain(input, 1.0)), [
        0,
        1000,
        -1000,
        32767,
        -32768,
      ]);
    });

    test('scales quiet audio up without touching the sign', () {
      final input = _pcm([100, -100, 0]);
      expect(_samples(DeepgramLiveService.applyPcm16Gain(input, 2.0)), [
        200,
        -200,
        0,
      ]);
    });

    test('clamps at full scale instead of wrapping', () {
      final input = _pcm([20000, -20000]);
      final out = _samples(DeepgramLiveService.applyPcm16Gain(input, 4.0));
      expect(out, [32767, -32768]);
    });

    test('preserves chunk length and ignores a trailing odd byte', () {
      final input = _pcm([100, 200]);
      final odd = Uint8List.fromList([...input, 0x7F]);
      final out = DeepgramLiveService.applyPcm16Gain(odd, 2.0);
      expect(out.length, odd.length);
      expect(_samples(out), [200, 400]);
    });

    test('empty chunk stays empty', () {
      expect(
        DeepgramLiveService.applyPcm16Gain(Uint8List(0), 3.0),
        isEmpty,
      );
    });
  });

  group('gainLabel', () {
    test('unity reads as 0.0 dB', () {
      expect(SettingsSpeechSection.gainLabel(1.0), '0.0 dB');
    });

    test('boost is signed, cut is not', () {
      expect(SettingsSpeechSection.gainLabel(2.0), '+6.0 dB');
      expect(SettingsSpeechSection.gainLabel(0.5), '-6.0 dB');
    });
  });
}
