import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../models/models.dart';
import '../../services/song_wishlist_service.dart';
import '../../services/theme_service.dart';
import '../glass_widgets.dart';

/// Songs the operator searched for and did not find.
///
/// The list is the "check these later" shelf: copy it into a lyrics site or an
/// AI assistant, open a web search per row, and delete the ones that have been
/// added to the library.
class SongWishlistModal extends StatelessWidget {
  const SongWishlistModal({super.key});

  static Future<void> show(BuildContext context) {
    return showDialog(
      context: context,
      barrierColor: ChancelColors.modalBarrier,
      builder: (_) => const SongWishlistModal(),
    );
  }

  SongWishlistService get _wishlist => SongWishlistService.instance;

  Future<void> _copyAll(BuildContext context) async {
    final text = _wishlist.copyAllText;
    if (text.isEmpty) return;
    await Clipboard.setData(ClipboardData(text: text));
    if (!context.mounted) return;
    GlassSnackbar.show(
      context,
      type: SnackType.success,
      title: 'Copied',
      message: _wishlist.count == 1
          ? 'The saved search is on the clipboard.'
          : '${_wishlist.count} saved searches are on the clipboard.',
    );
  }

  Future<void> _copyOne(BuildContext context, SongWishlistEntry entry) async {
    await Clipboard.setData(ClipboardData(text: entry.copyLine));
    if (!context.mounted) return;
    GlassSnackbar.show(
      context,
      type: SnackType.success,
      title: 'Copied',
      message: '"${entry.query}" is on the clipboard.',
    );
  }

  Future<void> _openSearch(
    BuildContext context,
    SongWishlistEntry entry,
  ) async {
    var opened = false;
    try {
      opened = await launchUrl(
        entry.searchUri,
        mode: LaunchMode.externalApplication,
      );
    } catch (_) {
      opened = false;
    }
    if (!opened && context.mounted) {
      GlassSnackbar.show(
        context,
        type: SnackType.error,
        title: 'Could Not Open Browser',
        message: 'Copy the song name and search for it manually.',
      );
    }
  }

  Future<void> _confirmClear(BuildContext context) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => GlassModalShell(
        width: 420,
        maxHeight: 260,
        icon: Icon(Icons.delete_sweep_outlined, color: ctx.colors.roseDanger),
        title: 'Clear the Wishlist?',
        subtitle: 'Every saved search will be removed.',
        body: Text(
          'Songs already added to the library are not touched. This only '
          'clears the list of searches that found nothing.',
          style: OutfitStyle.get(
            fontSize: 12,
            height: 1.4,
            color: ctx.colors.textSecondary,
          ),
        ),
        actions: [
          GlassButton(
            label: 'Cancel',
            onPressed: () => Navigator.of(ctx).pop(false),
          ),
          const SizedBox(width: 8),
          GlassButton(
            label: 'Clear All',
            isPrimary: true,
            icon: const Icon(Icons.delete_forever, size: 14),
            onPressed: () => Navigator.of(ctx).pop(true),
          ),
        ],
      ),
    );
    if (confirmed == true) await _wishlist.clear();
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return ListenableBuilder(
      listenable: _wishlist,
      builder: (context, _) {
        final entries = _wishlist.entries;
        return GlassModalShell(
          width: 560,
          maxHeight: 640,
          icon: Icon(
            Icons.bookmark_outline,
            color: colors.goldPrimary,
            size: 19,
          ),
          title: 'Song Wishlist',
          subtitle: 'Searches that found nothing',
          actions: [
            if (entries.isNotEmpty)
              GlassButton(
                label: 'Copy All',
                icon: const Icon(Icons.copy_all_rounded, size: 14),
                fontSize: 11.5,
                onPressed: () => _copyAll(context),
              ),
            if (entries.isNotEmpty) ...[
              const SizedBox(width: 8),
              GlassButton(
                label: 'Clear All',
                fontSize: 11.5,
                onPressed: () => _confirmClear(context),
              ),
            ],
            const Spacer(),
            GlassButton(
              label: 'Done',
              isPrimary: true,
              icon: const Icon(Icons.check, size: 14),
              onPressed: () => Navigator.of(context).pop(),
            ),
          ],
          body: entries.isEmpty
              ? const SizedBox(
                  height: 240,
                  child: Center(
                    child: MediaEmptyState(
                      icon: Icons.bookmark_border_rounded,
                      title: 'No Missing Songs Yet',
                      subtitle:
                          'Search for a song, then save the miss from the '
                          'results pane',
                    ),
                  ),
                )
              : Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    ConstrainedBox(
                      constraints: const BoxConstraints(maxHeight: 430),
                      child: ListView.separated(
                        shrinkWrap: true,
                        itemCount: entries.length,
                        separatorBuilder: (_, _) => const SizedBox(height: 8),
                        itemBuilder: (context, index) => _WishlistRow(
                          entry: entries[index],
                          onCopy: () => _copyOne(context, entries[index]),
                          onSearch: () => _openSearch(context, entries[index]),
                          onRemove: () => _wishlist.remove(entries[index].id),
                        ),
                      ),
                    ),
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        Icon(
                          Icons.lightbulb_outline_rounded,
                          size: 13,
                          color: colors.goldPrimary.withAlpha(190),
                        ),
                        const SizedBox(width: 6),
                        Expanded(
                          child: Text(
                            'Copy All puts one song per line on the '
                            'clipboard, ready for a lyrics site or an AI '
                            'assistant.',
                            style: OutfitStyle.get(
                              fontSize: 10.5,
                              color: colors.textSecondary,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
        );
      },
    );
  }
}

class _WishlistRow extends StatelessWidget {
  final SongWishlistEntry entry;
  final VoidCallback onCopy;
  final VoidCallback onSearch;
  final VoidCallback onRemove;

  const _WishlistRow({
    required this.entry,
    required this.onCopy,
    required this.onSearch,
    required this.onRemove,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final age = formatRelativeAge(entry.lastSeenAtEpochMs);

    return HoverBuilder(
      builder: (context, isHovered) => Container(
        padding: const EdgeInsets.fromLTRB(12, 9, 6, 9),
        decoration: BoxDecoration(
          color: colors.surfaceVariant.withAlpha(
            context.isDark ? (isHovered ? 100 : 60) : (isHovered ? 190 : 150),
          ),
          borderRadius: BorderRadius.circular(11),
          border: Border.all(
            color: isHovered ? colors.borderGlass : colors.borderSubtle,
          ),
        ),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    entry.query,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: OutfitStyle.get(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      color: colors.textPrimary,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    age == null ? 'Saved' : 'Saved · $age ago',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: OutfitStyle.get(
                      fontSize: 10.5,
                      color: colors.textSecondary,
                    ),
                  ),
                  if (entry.context.isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.only(top: 2),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.filter_alt_outlined,
                            size: 11,
                            color: colors.textMuted,
                          ),
                          const SizedBox(width: 3),
                          Flexible(
                            child: Text(
                              entry.context,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: OutfitStyle.get(
                                fontSize: 10.5,
                                color: colors.textMuted,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(width: 6),
            GlassIconButton(
              icon: Icons.travel_explore_rounded,
              tooltip: 'Search the web for this song',
              size: 28,
              iconSize: 14,
              onPressed: onSearch,
            ),
            const SizedBox(width: 4),
            GlassIconButton(
              icon: Icons.copy_rounded,
              tooltip: 'Copy this song',
              size: 28,
              iconSize: 13,
              onPressed: onCopy,
            ),
            const SizedBox(width: 4),
            GlassIconButton(
              icon: Icons.close_rounded,
              tooltip: 'Remove from wishlist',
              size: 28,
              iconSize: 14,
              iconColor: colors.roseDanger.withAlpha(190),
              onPressed: onRemove,
            ),
          ],
        ),
      ),
    );
  }
}
