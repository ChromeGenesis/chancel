import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

import 'bible_speech_parser.dart';

/// Two-stage STT transcript correction for the speech-to-scripture pipeline.
///
/// Stage 1 (offline, free, deterministic): the misrecognition dictionary in
/// [BibleSpeechParser.correctMisrecognitions] fixes known biblical
/// mishearings ("farmer mint" → "firmament").
///
/// Stage 2 (online, optional): an OpenAI-compatible chat completion (defaults
/// to Groq's llama-3.3-70b-versatile) repairs grammar, punctuation, and
/// fluency and catches mishearings beyond the dictionary. The rich
/// church-context system prompt is what makes this work — without it the
/// model happily "fixes" nonsense into plausible nonsense.
///
/// Lines are batched (index-aligned, one array element per input line) so a
/// batch of ~6 lines corrects in a few hundred ms for well under $0.001.
/// Any failure (no key, network error, mismatched line count) falls back to
/// the dictionary result — corrections never block or degrade the live UI.
class TranscriptCorrector {
  static const String defaultBaseUrl = 'https://api.groq.com/openai/v1';
  static const String defaultModel = 'llama-3.3-70b-versatile';

  /// Configured from app settings; the correction pass only runs when
  /// [enabled] is true and [apiKey] is non-empty.
  static String apiKey = '';
  static String baseUrl = defaultBaseUrl;
  static String model = defaultModel;
  static bool enabled = false;

  static const int _batchSize = 6;
  static const Duration _timeout = Duration(seconds: 12);

  /// Corrects [lines] (raw STT output) through both stages, preserving order
  /// and returning exactly one result per input line.
  static Future<List<String>> correctLines(List<String> lines) async {
    if (lines.isEmpty) return [];

    // Stage 1: deterministic dictionary (always runs, offline).
    final dict = lines
        .map((l) => BibleSpeechParser.correctMisrecognitions(l))
        .toList();

    // Stage 2: LLM pass — skip if not configured.
    if (!enabled || apiKey.trim().isEmpty) {
      return _postProcess(dict);
    }

    try {
      final corrected = await _llmCorrect(dict);
      if (corrected != null && corrected.length == dict.length) {
        return _postProcess(corrected);
      }
    } catch (e) {
      debugPrint('TranscriptCorrector: LLM pass failed, keeping dictionary: $e');
    }
    return _postProcess(dict);
  }

  /// Corrects [lines] in batches of [_batchSize], mapping results back by
  /// array position. Returns null on any failure so callers can fall back.
  static Future<List<String>?> _llmCorrect(List<String> lines) async {
    final results = List<String>.filled(lines.length, '');
    for (int i = 0; i < lines.length; i += _batchSize) {
      final chunk = lines.sublist(
        i,
        math.min(i + _batchSize, lines.length),
      );
      final corrected = await _chatCorrect(chunk);
      if (corrected == null) return null;
      if (corrected.length != chunk.length) return null;
      for (int j = 0; j < corrected.length; j++) {
        results[i + j] = corrected[j];
      }
    }
    return results;
  }

  static Future<List<String>?> _chatCorrect(List<String> lines) async {
    final res = await http
        .post(
          Uri.parse('${baseUrl.replaceAll(RegExp(r'/$'), '')}/chat/completions'),
          headers: {
            'Authorization': 'Bearer ${apiKey.trim()}',
            'Content-Type': 'application/json',
          },
          body: json.encode({
            'model': model,
            'temperature': 0,
            'max_tokens': 1024,
            'messages': [
              {'role': 'system', 'content': _systemPrompt},
              {'role': 'user', 'content': lines.join('\n')},
            ],
          }),
        )
        .timeout(_timeout);

    if (res.statusCode != 200) {
      debugPrint('TranscriptCorrector: HTTP ${res.statusCode} ${res.body}');
      return null;
    }

    final decoded = json.decode(res.body) as Map<String, dynamic>;
    final content = (decoded['choices'] as List<dynamic>)
        .first['message']['content']
        .toString();

    return _parseJsonArray(content);
  }

  /// Extracts a JSON array of strings from the model output, tolerating
  /// markdown fences or stray prose around it.
  static List<String>? _parseJsonArray(String content) {
    final start = content.indexOf('[');
    final end = content.lastIndexOf(']');
    if (start == -1 || end <= start) return null;
    final raw = content.substring(start, end + 1);
    try {
      final list = json.decode(raw) as List<dynamic>;
      return list.map((e) => e.toString().trim()).toList();
    } catch (e) {
      debugPrint('TranscriptCorrector: could not parse LLM output: $e');
      return null;
    }
  }

  /// Light deterministic cleanup: trim whitespace and capitalize the first
  /// letter of each line (the LLM is occasionally inconsistent about this).
  static List<String> _postProcess(List<String> lines) {
    return lines.map((l) {
      var t = l.trim();
      if (t.length >= 2 && !_isUpperCase(t.codeUnitAt(0))) {
        t = t[0].toUpperCase() + t.substring(1);
      }
      return t;
    }).toList();
  }

  static bool _isUpperCase(int codeUnit) =>
      codeUnit >= 65 && codeUnit <= 90;

  /// The rich church-context system prompt. This context is the whole game:
  /// with it the model corrects domain-specific mishearings it would never
  /// catch with a generic "fix the transcript" prompt. Keep it in sync with
  /// the dictionary when adding known mishearings.
  static const String _systemPrompt =
      'You are the STT-correction stage of a church presentation app. A '
      'pastor preaches and reads the Bible aloud; each input line is raw '
      'automatic speech-to-text output containing mishearings, dropped '
      'words, and broken grammar. Your ONLY job is to repair the transcript '
      'so it reflects what the pastor actually said. Rules: (1) Fix '
      'recognition errors, grammar, punctuation, capitalization, and '
      'dropped/merged words. (2) The content is ALWAYS biblical, so '
      'misheard words map to biblical vocabulary: farmer mint/farm a mint/'
      'farmament = firmament; have a cook = Habakkuk; milk is a deck/mel '
      'keys a deck = Melchizedek; so called = saw God; tester mint = '
      'testament; gas pill/gossip = gospel; a possel = an apostle; the law '
      '= the Lord ("the law is my shepherd" = "the Lord is my shepherd"); '
      'gets a many/get sem a knee = Gethsemane; pair a bull = parable; pony '
      'us = Pontius; zacky us/za key us = Zacchaeus; fairies = Pharisees; '
      'sad you sees = Sadducees; a fossil = an apostle; sign eye/sine eye = '
      'Sinai; sigh on = Zion; know less = knowledge; sink = think. (3) '
      'Preserve book names, chapter/verse numbers, proper names, and '
      'archaic KJV forms (thee, thou, ye, hath, doth, saith, unto, begat) '
      'exactly. (4) Do NOT add scripture that was not said, and do not '
      'paraphrase or "improve" the wording — only repair recognition and '
      'grammar. (5) If a line is a fragment that continues the previous '
      'line, keep it a fragment; never merge lines. (6) Output exactly one '
      'array element per input line, same order. (7) Output ONLY a JSON '
      'array of strings, no commentary, no markdown fences.';
}
