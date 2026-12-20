import 'package:flutter/material.dart';

import '../../services/song_wishlist_service.dart';
import '../../services/theme_service.dart';
import '../glass_widgets.dart';

/// The one save affordance for a song search that found nothing.
///
/// Shared by the Songs library empty state and the Order of Service song
/// picker, so "save this search" looks and behaves the same wherever the
/// operator hits a miss. It owns its own busy flag: a double click cannot
/// write the same query twice.
class SongWishlistSaveAction extends StatefulWidget {
  final String query;

  /// Active artist/language filter, saved with the entry.
  final String contextLabel;

  /// Opens the wishlist. Null hides the "View" link.
  final VoidCallback? onView;

  /// Smaller type and padding for pickers and other tight surfaces.
  final bool compact;

  const SongWishlistSaveAction({
    super.key,
    required this.query,
    this.contextLabel = '',
    this.onView,
    this.compact = false,
  });

  @override
  State<SongWishlistSaveAction> createState() => _SongWishlistSaveActionState();
}

class _SongWishlistSaveActionState extends State<SongWishlistSaveAction> {
  final SongWishlistService _wishlist = SongWishlistService.instance;
  bool _saving = false;

  Future<void> _save() async {
    if (_saving) return;
    setState(() => _saving = true);
    await _wishlist.save(widget.query, context: widget.contextLabel);
    if (mounted) setState(() => _saving = false);
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return ListenableBuilder(
      listenable: _wishlist,
      builder: (context, _) {
        if (widget.query.trim().isEmpty) return const SizedBox.shrink();

        if (_wishlist.contains(widget.query)) {
          return Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                Icons.check_circle_rounded,
                size: widget.compact ? 13 : 15,
                color: colors.emeraldLive,
              ),
              const SizedBox(width: 6),
              Text(
                'Saved to wishlist',
                style: OutfitStyle.get(
                  fontSize: widget.compact ? 10.5 : 11.5,
                  fontWeight: FontWeight.w600,
                  color: colors.textSecondary,
                ),
              ),
              if (widget.onView != null) ...[
                const SizedBox(width: 8),
                _WishlistLink(
                  label: 'View',
                  fontSize: widget.compact ? 10.5 : 11.5,
                  onTap: widget.onView!,
                ),
              ],
            ],
          );
        }

        return GlassButton(
          label: 'Save to wishlist',
          shortcut: 'Alt+W',
          icon: Icon(
            Icons.bookmark_add_outlined,
            size: widget.compact ? 13 : 14,
          ),
          fontSize: widget.compact ? 10.5 : 11.5,
          padding: EdgeInsets.symmetric(
            horizontal: widget.compact ? 10 : 14,
            vertical: widget.compact ? 6 : 9,
          ),
          tooltip: 'Keep this search so you can find the song later · Alt+W',
          onPressed: _saving ? null : _save,
        );
      },
    );
  }
}

/// Small gold text link used inside the save action and empty states.
class _WishlistLink extends StatelessWidget {
  final String label;
  final double fontSize;
  final VoidCallback onTap;

  const _WishlistLink({
    required this.label,
    required this.fontSize,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return HoverBuilder(
      builder: (context, isHovered) => GestureDetector(
        onTap: onTap,
        child: Text(
          label,
          style: OutfitStyle.get(
            fontSize: fontSize,
            fontWeight: FontWeight.w700,
            color: isHovered
                ? colors.goldPrimary
                : colors.goldPrimary.withAlpha(210),
          ),
        ),
      ),
    );
  }
}
