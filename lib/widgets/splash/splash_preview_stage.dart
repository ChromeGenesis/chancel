import 'package:flutter/material.dart';

import '../../models/models.dart';
import '../../services/display_theme_renderer.dart';
import 'church_splash_view.dart';

/// A splash lockup staged the way the projector shows it: on the active
/// display theme's own backdrop, scaled to fill the surface it is given.
///
/// This is the one preview shape for the splash template deck, the splash
/// editor's large preview and its style gallery. Before it existed each of
/// those hand-rolled a flat navy gradient with a shrink-only fit, so the
/// lockup rendered as a small strip floating in a tall black card — and the
/// backdrop bore no relation to the Midnight Gold / Crimson / custom CSS
/// the congregation would actually see.
///
/// [decoration] defaults to the Vantablack preset so a stage with no
/// live theme to read (tests, isolated previews) still looks like a stage.
/// Callers that know the live theme pass
/// `DisplayThemeRenderer.getThemeDecoration(state.theme)`.
///
/// Sizing is the caller's: give the stage tight constraints (an `Expanded`,
/// a fixed-size frame, a `StackFit.expand` slot) and the lockup scales —
/// up as well as down — to fill them. Under loose constraints it simply
/// wraps the lockup at its natural size.
class SplashPreviewStage extends StatelessWidget {
  final ChurchSplashInfo logo;
  final String fontFamily;
  final double nameFontSize;
  final double taglineFontSize;
  final double emblemSize;

  /// Backdrop to stage the lockup on. Null falls back to Vantablack.
  final BoxDecoration? decoration;

  /// Breathing room between the stage edge and the lockup. The asymmetric
  /// top inset some callers need (to clear overlay tags) is theirs to add
  /// around this widget, not baked in here.
  final double padding;

  const SplashPreviewStage({
    super.key,
    required this.logo,
    this.fontFamily = 'segoe',
    this.nameFontSize = 22,
    this.taglineFontSize = 8.5,
    this.emblemSize = 44,
    this.decoration,
    this.padding = 12,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration:
          decoration ??
          DisplayThemeRenderer.presets[kDefaultDisplayPreset]!.decoration,
      child: Padding(
        padding: EdgeInsets.all(padding),
        child: FittedBox(
          fit: BoxFit.contain,
          alignment: Alignment.center,
          child: ChurchSplashView(
            logo: logo,
            fontFamily: fontFamily,
            nameFontSize: nameFontSize,
            taglineFontSize: taglineFontSize,
            emblemSize: emblemSize,
          ),
        ),
      ),
    );
  }
}
