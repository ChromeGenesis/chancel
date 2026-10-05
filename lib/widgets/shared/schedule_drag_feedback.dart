import 'package:flutter/material.dart';

import 'text_style_cache.dart';

/// Floating feedback pill shown under the cursor while dragging an item to the schedule.
class ScheduleDragFeedback extends StatelessWidget {
  final IconData icon;
  final String title;
  final Color color;

  /// Gap (px) between the pointer and the top edge of the feedback pill.
  static const double kFeedbackDropOffset = 14.0;

  /// [DragAnchorStrategy] every schedule drag source must use.
  ///
  /// A `Draggable` places its feedback at `pointer - dragStartPoint`. The
  /// default [childDragAnchorStrategy] returns the touch point *inside the
  /// source card*, so grabbing a full-width list tile drew the small pill up to
  /// a whole card-height above the cursor and shifted it sideways by wherever
  /// the tile happened to be grabbed. Flutter hit-tests drop targets at the
  /// raw pointer position, so the visible pill and the drop hit test pointed at
  /// two different places: the Schedule tray only lit up once the cursor
  /// itself was over it, and the offset varied per grab — which is why the
  /// first drag attempt so often failed and had to be repeated.
  ///
  /// Returning a fixed offset anchors the pill just under the pointer and
  /// leaves hit testing exactly on it, so what you see is what you drop onto.
  /// Pass this as `Draggable.dragAnchorStrategy` and leave
  /// `Draggable.feedbackOffset` at its default `Offset.zero` — note that
  /// `feedbackOffset` shifts the *hit test* only, never the rendering, so
  /// setting it here would reintroduce the same split.
  static Offset anchorBelowPointer(
    Draggable<Object> draggable,
    BuildContext context,
    Offset position,
  ) => const Offset(0, -kFeedbackDropOffset);

  const ScheduleDragFeedback({
    super.key,
    required this.icon,
    required this.title,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        decoration: BoxDecoration(
          color: const Color(0xFF1E293B).withAlpha(230),
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: color.withAlpha(180), width: 1.2),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withAlpha(90),
              blurRadius: 12,
              offset: const Offset(0, 4),
            ),
          ],
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              padding: const EdgeInsets.all(3),
              decoration: BoxDecoration(
                color: color.withAlpha(50),
                borderRadius: BorderRadius.circular(4),
              ),
              child: Icon(icon, size: 13, color: color),
            ),
            const SizedBox(width: 7),
            ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 160),
              child: Text(
                title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: OutfitStyle.get(
                  fontSize: 11,
                  fontWeight: FontWeight.bold,
                  color: Colors.white,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
