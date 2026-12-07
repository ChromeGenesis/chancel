import 'package:flutter/material.dart';

/// Fits projection content to the stage it is given, with an explicit choice
/// between "fill the screen" and "never grow past natural size".
///
/// Why the [SizedBox.expand] wrapper matters: [FittedBox] lays its child out
/// with unbounded constraints, then sizes ITSELF to
/// `constraints.constrainSizeAndAttemptToPreserveAspectRatio(child.size)`.
/// That function never grows a size — so under loose constraints (a `Center`,
/// for instance) a compact lockup stays compact and `BoxFit.contain` has no
/// spare pixels to scale into. That is why the splash looked small on the TV
/// while scriptures and songs, whose natural width already fills the column,
/// looked correct.
///
/// Giving the FittedBox tight stage constraints makes `contain` scale sparse
/// content UP to the stage, while `scaleDown` keeps its clamp at 1.0 — dense
/// content (scripture, lyrics) still never grows. Both surfaces (projector
/// and live monitor) use this one widget so the operator's preview and the
/// output cannot drift apart again.
class ProjectionContentFit extends StatelessWidget {
  /// True for sparse slides (splash, media title cards, countdowns) that
  /// should scale up to the stage. False keeps the old wrap-at-natural-size
  /// behaviour used by scripture and song text.
  final bool fill;

  /// The wrap width at natural size, before any fit scaling. Keeps long
  /// paragraphs readable on a 1080p wall instead of letting them span the
  /// whole screen.
  final double maxWidth;

  final Widget child;

  const ProjectionContentFit({
    super.key,
    required this.child,
    this.fill = false,
    this.maxWidth = 1680,
  });

  @override
  Widget build(BuildContext context) {
    return SizedBox.expand(
      child: FittedBox(
        fit: fill ? BoxFit.contain : BoxFit.scaleDown,
        alignment: Alignment.center,
        child: ConstrainedBox(
          constraints: BoxConstraints(maxWidth: maxWidth),
          child: child,
        ),
      ),
    );
  }
}
