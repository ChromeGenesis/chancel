import 'dart:async';

import 'package:flutter/foundation.dart';

import 'aho_corasick_spotter.dart';
import 'bible_engine.dart';
import 'display_sync.dart';
import 'hypothesis_tracker.dart';
import 'logger.dart';
import 'transcript_corrector.dart';

/// Owns the live-speech → scripture-citation pipeline that used to live in
/// `OperatorScreenState`:
///
///  * the rolling window of recent transcript segments (raw + corrected) and
///    their sequence ids,
///  * reference + content citation detection, dedupe, and the ranked queue,
///  * the async LLM correction batching, and
///  * the auto-push cooldown guards.
///
/// The screen state owns the config ([translation], [testamentFilter],
/// [autoPush]) and the UI; this controller only calls back into it.
class SpeechCitationController {
  SpeechCitationController({
    required this.getTranslation,
    required this.getTestamentFilter,
    required this.isAutoPushEnabled,
    required this.onDetectedVersesChanged,
    required this.onAutoPush,
    this.getHypothesisThreshold,
  });

  /// Current display translation (read live; changes as the user switches).
  final String Function() getTranslation;

  /// Current testament filter for detection (read live).
  final BibleTestamentFilter Function() getTestamentFilter;

  /// Whether auto-push is enabled (read live from settings).
  final bool Function() isAutoPushEnabled;

  /// Confidence threshold for the AC hypothesis fast-path (read live from
  /// settings).  Falls back to [SettingsService.defaultHypothesisThreshold]
  /// when not provided.
  final double Function()? getHypothesisThreshold;

  /// Called whenever the detected-verses list mutates (state wraps in setState).
  final VoidCallback onDetectedVersesChanged;

  /// Auto-push hook — the screen pushes a verse to the display.
  final void Function(VerseItem verse) onAutoPush;

  // ── Detected citations (ranked queue) ─────────────────────────────────

  final List<DetectedCitation> _detectedVerses = [];
  List<DetectedCitation> get detectedVerses =>
      List.unmodifiable(_detectedVerses);

  // Correction visibility: whether a batch is in flight and the most recent
  // raw→corrected result, surfaced in the live strip so the operator can see
  // the LLM pass is working (and what it changed).
  bool _correctionBusy = false;
  String? _lastCorrectedRaw;
  String? _lastCorrectedText;
  bool get correctionBusy => _correctionBusy;
  String? get lastCorrectedRaw => _lastCorrectedRaw;
  String? get lastCorrectedText => _lastCorrectedText;

  // Rolling window of recent transcript segments. Used ONLY for structural
  // reference detection (book/number splits across lines) and as raw input to
  // content detection, which internally extracts the current utterance unit
  // so older, self-contained lines never pollute the search.
  final List<String> _recentSegments = [];
  // Parallel bookkeeping so async LLM corrections can be mapped back onto
  // the rolling window by sequence id, then re-detected without duplicates.
  final List<int> _segmentSeqs = [];
  final List<String> _correctedSegments = [];
  int _nextSegmentSeq = 0;

  // Lines queued for the async correction batch (raw + their sequence ids).
  final List<String> _pendingCorrection = [];
  final List<int> _pendingCorrectionSeqs = [];
  Timer? _correctionFlushTimer;
  static const int _correctionBatchSize = 6;

  /// Incremented when the mic is turned off so late async correction results
  /// cannot project a verse after the operator stopped listening.
  int _cancelGeneration = 0;

  // Single-flight guard for [detectCitations]: utterance ticks fire it
  // unawaited while [flushCorrection] can start overlapping runs — two runs
  // would race on _detectedVerses and duplicate the heavy content-detection
  // pipeline. A call arriving mid-run just marks the dirty bit; the runner
  // re-runs once with the latest window instead of stacking parallel runs.
  bool _detecting = false;
  bool _detectRerunDirty = false;
  List<String>? _detectRerunWindow;

  // Auto-push anti-flip guards: the last reference we pushed and when, so
  // residual audio / echoed speech / the async correction re-pass can't
  // replace a correct live verse with a worse detection within the cooldown.
  DateTime? _lastAutoPushTime;
  String? _lastAutoPushReference;
  static const Duration _autoPushCooldown = Duration(seconds: 6);

  bool _disposed = false;

  /// Multi-turn evidence accumulator for the AC fast-path.
  final HypothesisTracker _hypothesisTracker = HypothesisTracker();

  // Whether the last handleTranscript call was handled by the fast path
  // (exposed for diagnostics / test assertions).
  bool _lastCallWasFastPath = false;
  bool get lastCallWasFastPath => _lastCallWasFastPath;

  double get _threshold => getHypothesisThreshold?.call() ?? 0.85;

  /// Feeds one settled transcript line into the pipeline: updates the rolling
  /// window, then either detects citations immediately on the raw text (LLM
  /// correction disabled) or queues the line for the async LLM correction
  /// pass, which re-detects on the corrected text.
  void handleTranscript(String text) {
    // Keep a rolling window of the last 5 transcript segments so that
    // citations split across consecutive lines (e.g. "Mark" then "3 22")
    // are still detected. Reference detection below only looks at the last
    // 3 lines; content detection pulls in at most the immediately preceding
    // fragment, never the whole window.
    _recentSegments.add(text);
    _correctedSegments.add(text);
    _segmentSeqs.add(_nextSegmentSeq++);
    if (_recentSegments.length > 5) {
      _recentSegments.removeAt(0);
      _correctedSegments.removeAt(0);
      _segmentSeqs.removeAt(0);
    }

    // ── Fast path: Aho-Corasick spotter + hypothesis tracker ─────────────
    // Runs O(L) on the raw utterance before any regex or inverted-index work.
    // When the tracker clears the threshold with a fully resolved verse ref,
    // inject it directly and skip the slow tiers entirely (for this utterance).
    _lastCallWasFastPath = false;
    final spotterMatches = AhoCorasickSpotter.scan(
      text,
      testament: getTestamentFilter(),
    );
    _hypothesisTracker.accumulate(spotterMatches);

    final topHyp = _hypothesisTracker.topAboveThreshold(_threshold);
    // A hypothesis that was already injected must not block detection of the
    // next spoken reference. Only take the fast path for a genuinely new ref.
    final newHypothesis =
        topHyp != null &&
        !_detectedVerses.any((v) => v.reference == topHyp.reference);
    if (topHyp != null && isAutoPushEnabled() && newHypothesis) {
      unawaited(_injectFastPathHypothesis(topHyp));
      _lastCallWasFastPath = true;
      // Still queue the LLM correction pass for transcript quality, but do
      // NOT run the slow detection tiers for this utterance.
      queueCorrection(text);
      return;
    }

    // ── Slow path: existing regex + inverted-index + ONNX detection ───────
    // When the LLM correction pass is active, defer citation detection until
    // the corrected transcript lands in [flushCorrection] so scripture
    // results never surface before the correction runs. When it’s off, detect
    // immediately on the raw window (the dictionary still fixes known
    // mishearings at detection time).
    if (!TranscriptCorrector.isActive) {
      detectCitations(List<String>.unmodifiable(_recentSegments));
    }
    queueCorrection(text);
  }

  /// Injects a fast-path hypothesis directly as a [DetectedCitation], bypassing
  /// the regex and embedding tiers. The cooldown guard in [shouldAutoPush]
  /// still applies — the fast path is an accelerator, not a safety bypass.
  Future<void> _injectFastPathHypothesis(VerseHypothesis hyp) async {
    if (_disposed) return;

    final ref = hyp.reference;
    if (_detectedVerses.any((v) => v.reference == ref)) return;

    final verseText = await BibleEngine.getVerseText(
      ref,
      translation: getTranslation(),
    );
    if (_disposed) return;

    final now = DateTime.now();
    final timeStr = formatClock(now);
    final citation = DetectedCitation(
      id: '${ref}_${now.millisecondsSinceEpoch}',
      reference: ref,
      text: verseText,
      time: timeStr,
      matchedText: hyp.reference,
      translation: getTranslation(),
    );

    _detectedVerses.insert(0, citation);
    if (_detectedVerses.length > 30) {
      _detectedVerses.removeRange(30, _detectedVerses.length);
    }
    onDetectedVersesChanged();

    if (isAutoPushEnabled() && shouldAutoPush(citation)) {
      _lastAutoPushTime = now;
      _lastAutoPushReference = ref;
      _autoPushVerse(ref, verseText);
    }
  }

  /// Clears the hypothesis tracker. Call when the operator manually overrides
  /// the live verse so stale candidates don’t resurface immediately.
  void clearHypotheses() => _hypothesisTracker.clear();

  /// Runs reference + content detection over [window] (raw or corrected) and
  /// merges the results into the detected-verses queue, deduped by reference.
  /// Single-flight: overlapping calls (raw tick + correction flush) collapse
  /// into one run plus at most one re-run on the newest window.
  Future<void> detectCitations(List<String> window) async {
    if (_detecting) {
      _detectRerunDirty = true;
      _detectRerunWindow = window;
      return;
    }
    _detecting = true;
    try {
      await _runDetection(window);
    } finally {
      _detecting = false;
    }
    if (_disposed) return;
    if (_detectRerunDirty) {
      _detectRerunDirty = false;
      await detectCitations(
        List<String>.unmodifiable(_detectRerunWindow ?? const <String>[]),
      );
    }
  }

  Future<void> _runDetection(List<String> window) async {
    // 1. Reference-name detection (e.g. "John 3:16", "Genesis chapter 1").
    //    Structural refs legitimately split across lines ("Mark" / "3 22"),
    //    so we allow a tight window of the last 3 lines — old talk stays out.
    //    Misrecognition corrections fix misheard book names ("have a cook"
    //    → "habakkuk") without touching the verbatim transcript shown.
    final correctedWindow = window
        .map(BibleSpeechParser.correctMisrecognitions)
        .toList();
    final refDetected = BibleEngine.detectBibleReferencesFromWindow(
      correctedWindow.length > 3
          ? correctedWindow.sublist(correctedWindow.length - 3)
          : correctedWindow,
      testament: getTestamentFilter(),
    );

    // 2. Content detection — always searched against KJV, because quoted
    //    phrases in everyday speech ("For God so loved the world") are KJV
    //    phrasing regardless of what translation is currently displayed.
    //    The resolved reference is then fetched in the active translation
    //    below.
    final contentDetected = await BibleEngine.detectBibleReferencesFromContent(
      window,
      translation: 'KJV',
      testament: getTestamentFilter(),
    );

    // Merge, skipping anything already found by reference detection.
    final refRefs = refDetected.map((d) => d.reference).toSet();
    final allDetected = [
      ...refDetected,
      ...contentDetected.where((d) => !refRefs.contains(d.reference)),
    ];

    // Process detections in ranked order
    final newItemsToAdd = <DetectedCitation>[];

    for (final d in allDetected) {
      if (_detectedVerses.any((v) => v.reference == d.reference) ||
          newItemsToAdd.any((v) => v.reference == d.reference)) {
        continue;
      }

      final verseText = d.text.isNotEmpty
          ? d.text
          : await BibleEngine.getVerseText(
              d.reference,
              translation: getTranslation(),
            );

      final newCitation = DetectedCitation(
        id: '${d.reference}_${DateTime.now().millisecondsSinceEpoch}',
        reference: d.reference,
        text: verseText,
        time: d.time,
        matchedText: d.matchedText,
        translation: getTranslation(),
      );

      newItemsToAdd.add(newCitation);
    }

    if (newItemsToAdd.isNotEmpty) {
      // Insert maintaining the top-ranked order at the head of the list
      _detectedVerses.insertAll(0, newItemsToAdd);
      if (_detectedVerses.length > 30) {
        _detectedVerses.removeRange(30, _detectedVerses.length);
      }
      onDetectedVersesChanged();

      if (isAutoPushEnabled()) {
        // Auto-push the #1 highest-ranked detection from the batch, but never
        // flip an already-pushed verse to a different reference within the
        // cooldown window — residue/echo and the async correction re-pass
        // can't replace a correct citation with noise.
        final top = newItemsToAdd.first;
        if (shouldAutoPush(top)) {
          _lastAutoPushTime = DateTime.now();
          _lastAutoPushReference = top.reference;
          _autoPushVerse(top.reference, top.text);
        }
      }
    }
  }

  /// Builds the [VerseItem] for [reference] and hands it to [onAutoPush].
  /// Shared by both auto-push paths (fast-path hypothesis + slow-path
  /// detection) — they previously duplicated this construction and drifted.
  ///
  /// The reference is parsed through [BibleEngine.parseReferenceString] (the
  /// SSOT parser): it canonicalizes the book name and — critically — returns
  /// null for impossible references (chapter beyond the book, inverted
  /// ranges). The old inline fallback fabricated `chapter: 1, verse: 1`
  /// VerseItems for unparseable strings, projecting "Book 1:1" onto the
  /// congregation instead of nothing.
  void _autoPushVerse(String reference, String text) {
    final parsed = BibleEngine.parseReferenceString(reference);
    if (parsed == null) {
      Logger.warning('Auto-push skipped: unparseable reference "$reference"');
      return;
    }
    onAutoPush(
      VerseItem(
        reference: parsed.reference,
        book: parsed.book,
        chapter: parsed.chapter,
        verse: parsed.verseStart,
        text: text,
        translation: getTranslation(),
      ),
    );
  }

  /// Whether [top] may be auto-pushed to the display right now.
  ///
  /// Guards: (a) never re-push the verse already on screen; (b) never replace
  /// the live verse with a *different* reference within [_autoPushCooldown]
  /// of the last auto-push. A genuinely new quote after the cooldown still
  /// pushes normally.
  bool shouldAutoPush(DetectedCitation top) {
    if (top.reference ==
        DisplaySyncService.instance.state.activeScripture?.reference) {
      return false;
    }
    final now = DateTime.now();
    final last = _lastAutoPushTime;
    if (last != null &&
        now.difference(last) < _autoPushCooldown &&
        top.reference != _lastAutoPushReference) {
      return false;
    }
    return true;
  }

  /// Queues a raw line for the async LLM correction pass. Lines are batched
  /// (up to [_correctionBatchSize]) or flushed after a short idle so each LLM
  /// call has enough lines to correct while staying responsive.
  void queueCorrection(String text) {
    if (!TranscriptCorrector.isActive) return;
    _pendingCorrection.add(text);
    _pendingCorrectionSeqs.add(_nextSegmentSeq - 1);
    _correctionFlushTimer?.cancel();
    if (_pendingCorrection.length >= _correctionBatchSize) {
      flushCorrection();
    } else {
      _correctionFlushTimer = Timer(
        const Duration(milliseconds: 2500),
        flushCorrection,
      );
    }
  }

  /// Sends the pending batch to [TranscriptCorrector], maps the corrected
  /// lines back onto the rolling window by sequence id, then re-runs citation
  /// detection on the corrected text. Dedupe in the detected-verses queue
  /// keeps citations from appearing twice.
  /// Drops all pending speech work. Called when the mic pill is switched off.
  void cancel() {
    _cancelGeneration++;
    _correctionFlushTimer?.cancel();
    _correctionFlushTimer = null;
    _pendingCorrection.clear();
    _pendingCorrectionSeqs.clear();
    _recentSegments.clear();
    _correctedSegments.clear();
    _segmentSeqs.clear();
    _detectRerunDirty = false;
    _lastCallWasFastPath = false;
    _correctionBusy = false;
    onDetectedVersesChanged();
  }

  Future<void> flushCorrection() async {
    _correctionFlushTimer?.cancel();
    if (_pendingCorrection.isEmpty) return;
    final generation = _cancelGeneration;
    final rawLines = List<String>.from(_pendingCorrection);
    final seqs = List<int>.from(_pendingCorrectionSeqs);
    _pendingCorrection.clear();
    _pendingCorrectionSeqs.clear();

    _correctionBusy = true;
    onDetectedVersesChanged();
    final corrected = await TranscriptCorrector.correctLines(rawLines);
    if (_disposed || generation != _cancelGeneration) return;

    _correctionBusy = false;
    if (corrected.length == rawLines.length && corrected.isNotEmpty) {
      _lastCorrectedRaw = rawLines.last;
      _lastCorrectedText = corrected.last;
      for (int i = 0; i < corrected.length; i++) {
        final idx = _segmentSeqs.indexOf(seqs[i]);
        if (idx != -1) _correctedSegments[idx] = corrected[i];
      }
    }
    onDetectedVersesChanged();
    await detectCitations(List<String>.unmodifiable(_correctedSegments));
  }

  void dispose() {
    _disposed = true;
    _correctionFlushTimer?.cancel();
    _hypothesisTracker.clear();
  }
}
