import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';

/// Shared Strong's interlinear rendering — single source of truth for the
/// operator verse cards, the live-monitor preview, and the TV projector so
/// all three surfaces can never drift apart.

/// One KJV word aligned with its optional interlinear entry.
typedef AlignedInterlinearWord<T> = ({String kjvWord, T? interlinear});

/// Link color used for Strong's numbers across every surface.
const Color kStrongsLinkBlue = Color(0xFF42A5F5);

/// Accent color for the currently-selected (spotlighted) Strong's number.
const Color kStrongsActiveGold = Color(0xFFFFD54F);

/// (#99) Hoisted: recompiled on every alignInterlinear call otherwise.
final RegExp _whitespaceRunRegExp = RegExp(r'\s+');

/// Normalizes an English token for gloss matching. KJV words carry commas,
/// periods and semicolons; glosses carry spaces and occasional punctuation.
/// Strong's glosses are English, so an ASCII fold is sufficient here.
final RegExp _nonWord = RegExp(r'[^a-zA-Z0-9]');

List<String> _glossTokens(String gloss) => gloss
    .split(_whitespaceRunRegExp)
    .map((t) => t.replaceAll(_nonWord, '').toLowerCase())
    .where((t) => t.isNotEmpty)
    .toList();

String _kjvToken(String word) => word.replaceAll(_nonWord, '').toLowerCase();

/// Aligns the words of [verseText] with interlinear [words] entries by their
/// English gloss, not by source position.
///
/// Greek and Hebrew word order differs from the KJV. The old positional pass
/// put G2316 on "the" in John 3:16 because θεὸς comes after the verb in the
/// Greek but "God" comes before it in English. Matching glosses to the KJV
/// tokens keeps each Strong's id on the word it actually glosses.
///
/// Entries with an empty gloss (articles omitted in the KJV) are skipped and
/// never consume a KJV word. Multi-word glosses such as "only begotten" are
/// matched as a run, longest first, so "the" cannot steal the article from
/// "the world".
List<AlignedInterlinearWord<T>> alignInterlinear<T>(
  String verseText,
  List<T> words,
  String Function(T) englishOf,
) {
  final kjvWords = verseText.split(_whitespaceRunRegExp);
  final assigned = List<T?>.filled(kjvWords.length, null);
  final used = <int>{};

  final candidates = <({int source, List<String> tokens})>[];
  for (var i = 0; i < words.length; i++) {
    final tokens = _glossTokens(englishOf(words[i]));
    if (tokens.isEmpty) continue;
    candidates.add((source: i, tokens: tokens));
  }
  // Longest gloss first; ties keep source order so the first "that" gets the
  // first Strong's number that glosses it.
  candidates.sort((a, b) {
    final byLength = b.tokens.length.compareTo(a.tokens.length);
    return byLength != 0 ? byLength : a.source.compareTo(b.source);
  });

  for (final candidate in candidates) {
    for (
      var start = 0;
      start + candidate.tokens.length <= kjvWords.length;
      start++
    ) {
      var matches = true;
      for (
        var offset = 0;
        offset < candidate.tokens.length && matches;
        offset++
      ) {
        final position = start + offset;
        matches =
            !used.contains(position) &&
            _kjvToken(kjvWords[position]) == candidate.tokens[offset];
      }
      if (!matches) continue;

      for (var offset = 0; offset < candidate.tokens.length; offset++) {
        used.add(start + offset);
      }
      // A multi-word gloss belongs to the first word it covers; the rest
      // remain plain KJV text so no Strong's number is duplicated.
      assigned[start] = words[candidate.source];
      break;
    }
  }

  return [
    for (var i = 0; i < kjvWords.length; i++)
      (kjvWord: kjvWords[i], interlinear: assigned[i]),
  ];
}

/// Renders verse text inline with small underlined tappable Strong's numbers
/// after each word, e.g. "God G2316 so loved G25 …".
///
/// Owns its [TapGestureRecognizer]s and disposes them properly (recognizers
/// created inside a StatelessWidget build would leak). When [activeStrongs]
/// matches an entry, that number is highlighted so the operator can see what
/// the projector is spotlighting.
class StrongsInlineText<T> extends StatefulWidget {
  /// Pre-aligned words — build once with [alignInterlinear].
  final List<AlignedInterlinearWord<T>> aligned;

  /// Style for the verse words themselves.
  final TextStyle baseStyle;

  /// Extracts the Strong's id (e.g. "G2316") from an interlinear entry.
  final String Function(T) strongsOf;

  /// Font size of the Strong's numbers.
  final double strongsFontSize;

  /// Called when a Strong's number is tapped. When null the numbers still
  /// render but are not interactive (e.g. on the projector).
  final ValueChanged<String>? onTapStrongs;

  /// Currently selected Strong's number to highlight, if any.
  final String? activeStrongs;

  final TextAlign textAlign;

  const StrongsInlineText({
    super.key,
    required this.aligned,
    required this.baseStyle,
    required this.strongsOf,
    this.strongsFontSize = 10,
    this.onTapStrongs,
    this.activeStrongs,
    this.textAlign = TextAlign.start,
  });

  @override
  State<StrongsInlineText<T>> createState() => _StrongsInlineTextState<T>();
}

class _StrongsInlineTextState<T> extends State<StrongsInlineText<T>> {
  List<TapGestureRecognizer>? _recognizers;

  void _disposeRecognizers() {
    _recognizers?.forEach((r) => r.dispose());
    _recognizers = null;
  }

  @override
  void dispose() {
    _disposeRecognizers();
    super.dispose();
  }

  TextStyle _numberStyle(bool active) {
    final color = active ? kStrongsActiveGold : kStrongsLinkBlue;
    return TextStyle(
      fontSize: widget.strongsFontSize,
      fontWeight: FontWeight.w800,
      color: color,
      letterSpacing: 0.2,
      decoration: TextDecoration.underline,
      decorationColor: color.withAlpha(active ? 255 : 180),
      decorationThickness: 1.5,
    );
  }

  TextSpan _numberSpan(String kjvWord, T entry, String? activeId) {
    final id = widget.strongsOf(entry);
    final isActive = activeId != null && id.toUpperCase() == activeId;

    TapGestureRecognizer? recognizer;
    final onTap = widget.onTapStrongs;
    if (onTap != null) {
      recognizer = TapGestureRecognizer()..onTap = () => onTap(id);
      (_recognizers ??= []).add(recognizer);
    }

    return TextSpan(
      // A normal space lets the number wrap onto the next line on its own,
      // where it reads as the label of the following word. A non-breaking
      // space keeps "God G2316" together on one line.
      text: '\u00A0$id',
      style: _numberStyle(isActive),
      recognizer: recognizer,
    );
  }

  @override
  Widget build(BuildContext context) {
    // Fresh spans each build; old recognizers are disposed first.
    _disposeRecognizers();

    final activeId = widget.activeStrongs?.toUpperCase();
    final last = widget.aligned.length - 1;

    return RichText(
      textAlign: widget.textAlign,
      text: TextSpan(
        style: widget.baseStyle,
        children: [
          for (var i = 0; i <= last; i++) ...[
            TextSpan(text: widget.aligned[i].kjvWord),
            if (widget.aligned[i].interlinear != null)
              _numberSpan(
                widget.aligned[i].kjvWord,
                widget.aligned[i].interlinear as T,
                activeId,
              ),
            if (i < last) const TextSpan(text: ' '),
          ],
        ],
      ),
    );
  }
}
