import 'dart:io';

import 'package:flutter/material.dart';

import '../../models/media_models.dart';
import '../../services/video_thumbnail_manager.dart';

/// Shared projection surface for photos and videos.
///
/// One widget owns the three framings so the operator's confidence monitor,
/// the fullscreen preview and the real projector cannot drift apart:
///
/// - [MediaFitMode.smart] shows the whole frame and fills the spare stage with
///   a soft, darkened copy of the same image. A portrait poster stays fully
///   visible on a 16:9 screen without black pillars.
/// - [MediaFitMode.fit] shows the whole frame on black.
/// - [MediaFitMode.fill] covers the stage and crops the overhanging axis.
///
/// Scale and focus are applied on top of the chosen framing. Focus is a
/// normalized alignment (-1..1) so a drag on the small monitor maps to the
/// same crop on every output window.
class ProjectedPhoto extends StatelessWidget {
  final String path;
  final MediaFitMode fit;
  final double zoom;
  final double focusX;
  final double focusY;
  final int cacheWidth;

  const ProjectedPhoto({
    super.key,
    required this.path,
    required this.fit,
    this.zoom = 1.0,
    this.focusX = 0.0,
    this.focusY = 0.0,
    this.cacheWidth = 1920,
  });

  @override
  Widget build(BuildContext context) {
    final alignment = Alignment(focusX, focusY);
    final foreground = Image.file(
      File(path),
      fit: fit == MediaFitMode.fill ? BoxFit.cover : BoxFit.contain,
      alignment: alignment,
      cacheWidth: cacheWidth,
      gaplessPlayback: true,
      filterQuality: FilterQuality.medium,
      errorBuilder: (_, _, _) => const Center(
        child: Icon(Icons.broken_image, color: Colors.white38, size: 72),
      ),
    );

    return ClipRect(
      child: Stack(
        fit: StackFit.expand,
        children: [
          if (fit == MediaFitMode.smart)
            SoftMediaBackdrop(path: path, alignment: alignment)
          else
            const ColoredBox(color: Colors.black),
          Transform.scale(scale: zoom, alignment: alignment, child: foreground),
        ],
      ),
    );
  }
}

/// Soft, dimmed colour wash used behind a contained portrait frame.
///
/// Deliberately rendered from a ~48 px decode instead of a live Gaussian
/// blur: the projector runs on Flutter's software renderer on Linux, where a
/// full-screen `ImageFilter` costs more than it adds. At this size the source
/// is reduced to its large colour masses, so the side bands echo the poster
/// without painting giant ghost faces beside it.
class SoftMediaBackdrop extends StatelessWidget {
  final String path;
  final Alignment alignment;
  final int cacheWidth;

  const SoftMediaBackdrop({
    super.key,
    required this.path,
    this.alignment = Alignment.center,
    this.cacheWidth = 48,
  });

  @override
  Widget build(BuildContext context) {
    return RepaintBoundary(
      child: Stack(
        fit: StackFit.expand,
        children: [
          Image.file(
            File(path),
            fit: BoxFit.cover,
            alignment: alignment,
            cacheWidth: cacheWidth,
            filterQuality: FilterQuality.medium,
            excludeFromSemantics: true,
            errorBuilder: (_, _, _) => const ColoredBox(color: Colors.black),
          ),
          const ColoredBox(color: Color(0x8C000000)),
        ],
      ),
    );
  }
}

/// Resolves a video's saved poster frame and paints it as a soft backdrop.
///
/// The real video plays in a [Video] widget above this. The still backdrop is
/// enough for a portrait clip on a wide screen and avoids a second decoder.
class VideoBackdrop extends StatefulWidget {
  final String path;
  final Alignment alignment;

  const VideoBackdrop({
    super.key,
    required this.path,
    this.alignment = Alignment.center,
  });

  @override
  State<VideoBackdrop> createState() => _VideoBackdropState();
}

class _VideoBackdropState extends State<VideoBackdrop> {
  final VideoThumbnailManager _thumbnails = VideoThumbnailManager.instance;
  String? _thumbPath;

  @override
  void initState() {
    super.initState();
    _thumbnails.addListener(_onThumbnail);
    _resolve();
  }

  @override
  void didUpdateWidget(covariant VideoBackdrop oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.path != widget.path) {
      _thumbPath = null;
      _resolve();
    }
  }

  @override
  void dispose() {
    _thumbnails.removeListener(_onThumbnail);
    super.dispose();
  }

  void _resolve() {
    final cached = _thumbnails.getCachedThumbnail(widget.path);
    if (cached != null) {
      _thumbPath = cached;
      return;
    }
    // Enqueues generation for a video the library has not touched yet.
    _thumbnails.getOrGenerateThumbnail(widget.path);
  }

  void _onThumbnail() {
    if (!mounted || _thumbPath != null) return;
    final cached = _thumbnails.getCachedThumbnail(widget.path);
    if (cached != null) setState(() => _thumbPath = cached);
  }

  @override
  Widget build(BuildContext context) {
    final thumb = _thumbPath;
    if (thumb == null) return const ColoredBox(color: Colors.black);
    return SoftMediaBackdrop(path: thumb, alignment: widget.alignment);
  }
}
