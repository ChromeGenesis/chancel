// lib/services/hypothesis_tracker.dart
//
// Multi-turn hypothesis accumulator for the speech-to-scripture fast path.
//
// Each finalised Deepgram utterance feeds SpotterMatch results from
// AhoCorasickSpotter into this tracker.  Evidence scores compound across
// consecutive utterances and decay over time, so:
//  - A weakly matched book name that recurs several times quickly crosses the
//    auto-push threshold without false-positives from a single mention.
//  - Stale hypotheses from earlier in the sermon gradually fade and cannot
//    ghost back to the surface minutes later.

import 'aho_corasick_spotter.dart';

// ─── Hypothesis model ─────────────────────────────────────────────────────────

class VerseHypothesis {
  /// Canonical "Book C:V" reference string, or a bare book name when no verse
  /// has been resolved yet.
  final String reference;

  /// Whether [reference] is a fully resolved verse (true) or only a book/
  /// chapter (false). Only fully resolved hypotheses can trigger auto-push.
  final bool isVerseResolved;

  /// Accumulated evidence score (0.0 – 1.0, capped).  Compounds on each
  /// reinforcing utterance and decays towards zero when the hypothesis is
  /// not mentioned.
  double evidenceScore;

  /// Total number of utterances that have contributed evidence.
  int hitCount;

  /// Timestamp of the most recent reinforcement (used for decay calculation).
  DateTime lastSeen;

  /// The strongest [SpotterMatchKind] seen so far for this hypothesis.
  SpotterMatchKind strongestKind;

  VerseHypothesis({
    required this.reference,
    required this.isVerseResolved,
    required this.evidenceScore,
    required this.hitCount,
    required this.lastSeen,
    required this.strongestKind,
  });
}

// ─── Tracker ──────────────────────────────────────────────────────────────────

class HypothesisTracker {
  HypothesisTracker({this.decayHalfLifeSeconds = 30});

  /// Half-life in seconds: evidence halves after this many seconds without
  /// reinforcement. Default 30s suits typical sermon pacing.
  final int decayHalfLifeSeconds;

  /// Maximum number of live hypotheses tracked simultaneously.
  static const int _maxHypotheses = 10;

  /// Strength ranking for [SpotterMatchKind]: a resolved verse reference is
  /// the strongest evidence, then a famous key-phrase, then exact/fuzzy book
  /// mentions. (The enum's declaration order is NOT a strength order.)
  static int _kindRank(SpotterMatchKind kind) => switch (kind) {
    SpotterMatchKind.verseRef => 3,
    SpotterMatchKind.keyPhrase => 2,
    SpotterMatchKind.exactBook => 1,
    SpotterMatchKind.fuzzyBook => 0,
  };

  /// Compounding factor applied to each new hit: new = existing + newScore × (1 − existing).
  static const double _compoundFactor = 1.0;

  final List<VerseHypothesis> _hypotheses = [];

  /// Immutable snapshot of the current hypothesis list, ranked by score.
  List<VerseHypothesis> get hypotheses => List.unmodifiable(_hypotheses);

  /// Feeds [matches] from one AhoCorasickSpotter scan into the tracker.
  ///
  /// For each match:
  ///  - If a hypothesis for its reference already exists, its score compounds.
  ///  - Otherwise a new hypothesis is created.
  ///  - Stale hypotheses are decayed before any update.
  ///  - The list is pruned to [_maxHypotheses] after each call.
  void accumulate(List<SpotterMatch> matches) {
    if (matches.isEmpty) {
      _applyDecay();
      return;
    }

    _applyDecay();

    for (final match in matches) {
      // Only track matches that have at least a book name.
      final ref = match.verseRef ?? match.bookName;
      if (ref == null) continue;

      final existing =
          _hypotheses.where((h) => h.reference == ref).firstOrNull;

      if (existing != null) {
        // Compound: score → score + newEvidence × (1 − score)
        existing.evidenceScore =
            (existing.evidenceScore +
                    match.score * _compoundFactor * (1 - existing.evidenceScore))
                .clamp(0.0, 1.0);
        existing.hitCount++;
        existing.lastSeen = DateTime.now();
        if (_kindRank(match.kind) > _kindRank(existing.strongestKind)) {
          existing.strongestKind = match.kind;
        }
        // Upgrade to full verse resolution if we now have one.
        if (match.verseRef != null && !existing.isVerseResolved) {
          // Can't change final field; replace with new object at same position.
          final idx = _hypotheses.indexOf(existing);
          _hypotheses[idx] = VerseHypothesis(
            reference: match.verseRef!,
            isVerseResolved: true,
            evidenceScore: existing.evidenceScore,
            hitCount: existing.hitCount,
            lastSeen: existing.lastSeen,
            strongestKind: match.kind,
          );
        }
      } else {
        _hypotheses.add(
          VerseHypothesis(
            reference: ref,
            isVerseResolved: match.verseRef != null,
            evidenceScore: match.score.clamp(0.0, 1.0),
            hitCount: 1,
            lastSeen: DateTime.now(),
            strongestKind: match.kind,
          ),
        );
      }
    }

    // Rank by evidence score, then prune excess.
    _hypotheses.sort((a, b) => b.evidenceScore.compareTo(a.evidenceScore));
    if (_hypotheses.length > _maxHypotheses) {
      _hypotheses.removeRange(_maxHypotheses, _hypotheses.length);
    }
  }

  /// Returns the leading fully-resolved hypothesis if its evidence score is
  /// at or above [threshold], or null when confidence is insufficient.
  ///
  /// Only fully resolved verse references (not bare book names) can return
  /// here, so callers can safely use [VerseHypothesis.reference] as a verse
  /// reference string.
  VerseHypothesis? topAboveThreshold(double threshold) {
    _applyDecay();
    for (final h in _hypotheses) {
      if (h.isVerseResolved && h.evidenceScore >= threshold) return h;
    }
    return null;
  }

  /// Resets all hypotheses.  Call when the operator manually overrides the
  /// live verse so stale candidates don't resurface immediately after.
  void clear() => _hypotheses.clear();

  /// Applies exponential decay to all hypotheses based on elapsed time since
  /// each was last seen.  Removes hypotheses whose score drops below 0.05.
  void _applyDecay() {
    final now = DateTime.now();
    _hypotheses.removeWhere((h) {
      final elapsedSeconds = now.difference(h.lastSeen).inMilliseconds / 1000.0;
      // Exponential half-life: score × 0.5^(elapsed / halfLife)
      final decayFactor = _pow05(elapsedSeconds / decayHalfLifeSeconds);
      h.evidenceScore = (h.evidenceScore * decayFactor).clamp(0.0, 1.0);
      return h.evidenceScore < 0.05;
    });
  }

  /// Fast approximation of 0.5^x using the natural-log identity.
  static double _pow05(double x) {
    if (x <= 0) return 1.0;
    // 0.5^x = e^(x · ln 0.5) = e^(-0.693147 · x)
    return _exp(-0.693147 * x);
  }

  /// Taylor-series approximation of e^x, accurate to < 0.1% for |x| ≤ 30.
  static double _exp(double x) {
    if (x < -30) return 0.0;
    if (x > 30) return 1e13; // won't happen given decay direction
    double result = 1.0;
    double term = 1.0;
    for (int i = 1; i <= 12; i++) {
      term *= x / i;
      result += term;
      if (term.abs() < 1e-10) break;
    }
    return result < 0 ? 0.0 : result;
  }
}
