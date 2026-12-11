import 'package:flutter/material.dart';

import '../../models/media_models.dart';
import '../../services/theme_service.dart';
import '../glass_widgets.dart';

/// Compact framing controls for the photo or video that is currently on air.
///
/// Lives in the media library above the grid, so the operator never has to
/// hunt through a menu while the item is live. Smart is the no-crop default;
/// Fit and Fill are one click away, and the same row carries the scale.
class LiveMediaDisplayBar extends StatelessWidget {
  final MediaFitMode fit;
  final double zoom;
  final bool isVideo;
  final ValueChanged<MediaFitMode> onFitChanged;
  final VoidCallback onZoomIn;
  final VoidCallback onZoomOut;
  final VoidCallback onReset;

  const LiveMediaDisplayBar({
    super.key,
    required this.fit,
    required this.zoom,
    required this.isVideo,
    required this.onFitChanged,
    required this.onZoomIn,
    required this.onZoomOut,
    required this.onReset,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;

    final modes = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(
          isVideo ? Icons.movie_outlined : Icons.image_outlined,
          size: 13,
          color: colors.primary,
        ),
        const SizedBox(width: 6),
        Text(
          'ON SCREEN',
          style: OutfitStyle.get(
            fontSize: 9,
            fontWeight: FontWeight.bold,
            letterSpacing: 0.8,
            color: colors.textSecondary,
          ),
        ),
        const SizedBox(width: 10),
        GlassSegmentedControl<MediaFitMode>(
          selectedValue: fit,
          onValueChanged: onFitChanged,
          children: const {
            MediaFitMode.smart: Tooltip(
              message: 'Whole frame, soft blurred sides. Nothing is cropped.',
              child: Text('Smart'),
            ),
            MediaFitMode.fit: Tooltip(
              message: 'Whole frame on black.',
              child: Text('Fit'),
            ),
            MediaFitMode.fill: Tooltip(
              message:
                  'Fill the screen and crop the edges. Drag the monitor '
                  'to choose what stays.',
              child: Text('Fill'),
            ),
          },
        ),
      ],
    );

    final scale = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        _ScaleButton(
          icon: Icons.remove,
          tooltip: 'Smaller (Ctrl −)',
          onTap: onZoomOut,
        ),
        Tooltip(
          message: 'Reset scale and crop focus (Ctrl 0)',
          child: GestureDetector(
            onTap: onReset,
            child: Container(
              width: 48,
              alignment: Alignment.center,
              child: Text(
                '${(zoom * 100).round()}%',
                style: OutfitStyle.get(
                  fontSize: 11,
                  fontWeight: FontWeight.w600,
                  color: colors.textPrimary,
                ),
              ),
            ),
          ),
        ),
        _ScaleButton(
          icon: Icons.add,
          tooltip: 'Larger (Ctrl +)',
          onTap: onZoomIn,
        ),
      ],
    );

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
      decoration: BoxDecoration(
        color: colors.surfaceGlass,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: colors.borderSubtle),
      ),
      child: LayoutBuilder(
        builder: (context, constraints) {
          if (constraints.maxWidth < 520) {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                modes,
                const SizedBox(height: 6),
                Align(alignment: Alignment.centerRight, child: scale),
              ],
            );
          }
          return Row(
            children: [
              Expanded(child: modes),
              scale,
            ],
          );
        },
      ),
    );
  }
}

class _ScaleButton extends StatelessWidget {
  final IconData icon;
  final String tooltip;
  final VoidCallback onTap;

  const _ScaleButton({
    required this.icon,
    required this.tooltip,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return IconButton(
      tooltip: tooltip,
      onPressed: onTap,
      icon: Icon(icon, size: 14),
      visualDensity: VisualDensity.compact,
      padding: EdgeInsets.zero,
      constraints: const BoxConstraints.tightFor(width: 24, height: 24),
      color: context.colors.textSecondary,
    );
  }
}
