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

/// Greedily aligns the words of [verseText] with interlinear [words] entries.
///
/// The interlinear stream can hold more entries than the KJV text has words
/// (Greek articles, Hebrew construct chains), so entries whose [englishOf]
/// gloss is empty are skipped and never consume a KJV word.
List<AlignedInterlinearWord<T>> alignInterlinear<T>(
  String verseText,
  List<T> words,
  String Function(T) englishOf,
) {
  final kjvWords = verseText.split(_whitespaceRunRegExp);
  final aligned = <AlignedInterlinearWord<T>>[];
  var iw = 0;
  for (final kw in kjvWords) {
    while (iw < words.length && englishOf(words[iw]).isEmpty) {
      iw++;
    }
    aligned.add((
      kjvWord: kw,
      interlinear: iw < words.length ? words[iw] : null,
    ));
    iw++;
  }
  return aligned;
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
      text: ' $id',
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
