import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../models/models.dart';
import '../../../services/display_sync.dart';
import '../../../services/service_order_service.dart';
import '../../../services/theme_service.dart';
import '../../../widgets/glass_widgets.dart';
import 'service_cue_card.dart';
import 'service_cue_editor_modal.dart';
import 'service_inspector_pane.dart';
import 'service_plan_editor_modal.dart';
import 'service_run_clock.dart';

class OrderOfServiceView extends StatefulWidget {
  final VoidCallback? onRefresh;

  /// True while this workspace is the active center tab. The run-sheet's
  /// Enter/Space/PageUp/PageDown bindings only bind while active — the view
  /// stays alive inside the IndexedStack, and an always-bound Focus(autofocus)
  /// used to steal primary focus so Enter in ANY workspace also fired the
  /// selected schedule cue (the phantom "Live" badge).
  final bool isActive;

  const OrderOfServiceView({super.key, this.onRefresh, this.isActive = true});

  @override
  State<OrderOfServiceView> createState() => _OrderOfServiceViewState();
}

class _OrderOfServiceViewState extends State<OrderOfServiceView> {
  final ServiceOrderService _service = ServiceOrderService.instance;
  final DisplaySyncService _displaySync = DisplaySyncService.instance;

  int _selectedCueIndex = 0;

  // Rebind the (de)activation of the run-sheet shortcuts when the tab
  // becomes active again — inactive tabs must never own Enter/Space.
  @override
  void didUpdateWidget(OrderOfServiceView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!oldWidget.isActive && widget.isActive && mounted) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) setState(() {});
      });
    }
  }

  // DisplayState signature covering what isCueLive reads. Sync notifications
  // that don't change it (video progress ticks, transport flags) no longer
  // rebuild the whole run-sheet — even while hidden in the IndexedStack.
  String _liveSignature = '';

  @override
  void initState() {
    super.initState();
    _service.addListener(_onServiceStateChanged);
    _displaySync.addListener(_onDisplaySyncChanged);
    _liveSignature = _computeLiveSignature();
  }

  @override
  void dispose() {
    _service.removeListener(_onServiceStateChanged);
    _displaySync.removeListener(_onDisplaySyncChanged);
    super.dispose();
  }

  void _onServiceStateChanged() {
    if (mounted) setState(() {});
  }

  void _onDisplaySyncChanged() {
    if (!mounted) return;
    final sig = _computeLiveSignature();
    if (sig != _liveSignature) {
      _liveSignature = sig;
      setState(() {});
    }
  }

  String _computeLiveSignature() {
    final s = _displaySync.state;
    return [
      s.isLive,
      s.isBlack,
      s.isClear,
      s.contentType.name,
      s.activeSongSlide?.songId,
      s.activeSongSlide?.songTitle,
      s.activeScripture?.reference,
      s.activeCountdown?.id,
      s.activeCountdown?.title,
      s.activeVideoPath,
      s.activePhotoPath,
      s.activeMedia?.id,
      s.activeMedia?.title,
      s.churchLogo.template,
      s.churchLogo.id,
      s.churchLogo.name,
      s.churchLogo.tagline,
    ].join('|');
  }

  void _openAddCueModal() {
    ServiceCueEditorModal.show(
      context,
      onSave: (newCue) {
        _service.addCue(newCue);
        GlassSnackbar.show(
          context,
          type: SnackType.success,
          title: 'Cue Added',
          message: '"${newCue.title}" added to service plan.',
        );
      },
    );
  }

  void _openEditCueModal(ServiceCueItem cue) {
    ServiceCueEditorModal.show(
      context,
      initialCue: cue,
      onSave: (updated) {
        _service.updateCue(updated);
        GlassSnackbar.show(
          context,
          type: SnackType.info,
          title: 'Cue Updated',
          message: '"${updated.title}" updated.',
        );
      },
    );
  }

  /// True while the operator is typing in a field — the inspector's notes and
  /// title boxes. Delete / Backspace / Ctrl+D must edit text there, not the
  /// run-sheet, and those keys DO reach the ancestor [CallbackShortcuts].
  bool get _isTypingInField {
    final ctx = FocusManager.instance.primaryFocus?.context;
    if (ctx == null) return false;
    if (ctx.widget is EditableText) return true;
    return ctx.findAncestorWidgetOfExactType<EditableText>() != null;
  }

  /// Copies [cue] in below itself and selects the copy, so a repeated block
  /// (song → scripture → same song) is two keystrokes instead of a new modal.
  Future<void> _duplicateCue(ServiceCueItem cue) async {
    final newId = await _service.duplicateCue(cue.id);
    if (!mounted || newId == null) return;
    final items = _service.activePlan?.items ?? const <ServiceCueItem>[];
    final newIndex = items.indexWhere((i) => i.id == newId);
    setState(() {
      if (newIndex != -1) _selectedCueIndex = newIndex;
    });
    GlassSnackbar.show(
      context,
      type: SnackType.info,
      title: 'Cue Duplicated',
      message: '"${cue.title}" copied in below.',
    );
  }

  /// Moves the selected cue one slot in the given direction and keeps it
  /// selected — the keyboard equivalent of dragging it one row.
  void _nudgeSelectedCue(int delta) {
    final items = _service.activePlan?.items ?? const <ServiceCueItem>[];
    final from = _selectedCueIndex;
    final to = from + delta;
    if (delta == 0 || from < 0 || from >= items.length) return;
    if (to < 0 || to >= items.length) return;
    // moveCue takes post-removal indices, which for a single-slot shift is
    // exactly `to`.
    _service.moveCue(from, to);
    setState(() => _selectedCueIndex = to);
  }

  void _deleteSelectedCue() {
    if (_isTypingInField) return;
    final items = _service.activePlan?.items ?? const <ServiceCueItem>[];
    if (_selectedCueIndex < 0 || _selectedCueIndex >= items.length) return;
    _confirmDeleteCue(items[_selectedCueIndex]);
  }

  void _confirmDeleteCue(ServiceCueItem cue) {
    showDialog(
      context: context,
      builder: (ctx) => GlassModalShell(
        width: 400,
        maxHeight: 220,
        icon: Icon(
          Icons.delete_outline,
          color: ctx.colors.roseDanger,
          size: 20,
        ),
        title: 'Delete Service Cue',
        subtitle: 'Are you sure you want to remove "${cue.title}"?',
        actions: [
          GlassButton(
            label: 'Cancel',
            onPressed: () => Navigator.of(ctx).pop(),
          ),
          const SizedBox(width: 8),
          GlassButton(
            label: 'Remove Cue',
            isPrimary: true,
            icon: const Icon(Icons.delete_forever, size: 14),
            onPressed: () {
              Navigator.of(ctx).pop();
              _service.removeCue(cue.id);
              GlassSnackbar.show(
                context,
                type: SnackType.info,
                title: 'Cue Removed',
                message: '"${cue.title}" removed from run-sheet.',
              );
            },
          ),
        ],
        body: Text(
          'This will remove the item from the active service flow.',
          style: OutfitStyle.get(fontSize: 12, color: ctx.colors.textSecondary),
        ),
      ),
    );
  }

  void _confirmDeletePlan(ServicePlan plan) {
    showDialog(
      context: context,
      builder: (ctx) => GlassModalShell(
        width: 420,
        maxHeight: 230,
        icon: Icon(
          Icons.delete_sweep_outlined,
          color: ctx.colors.roseDanger,
          size: 20,
        ),
        title: 'Delete Service Plan',
        subtitle: 'Are you sure you want to delete "${plan.title}"?',
        actions: [
          GlassButton(
            label: 'Cancel',
            onPressed: () => Navigator.of(ctx).pop(),
          ),
          const SizedBox(width: 8),
          GlassButton(
            label: 'Delete Plan',
            isPrimary: true,
            icon: const Icon(Icons.delete_forever, size: 14),
            onPressed: () {
              Navigator.of(ctx).pop();
              _service.deletePlan(plan.id);
              GlassSnackbar.show(
                context,
                type: SnackType.info,
                title: 'Plan Deleted',
                message: '"${plan.title}" was removed.',
              );
            },
          ),
        ],
        body: Text(
          'This will permanently delete this entire service plan and its run-sheet.',
          style: OutfitStyle.get(fontSize: 12, color: ctx.colors.textSecondary),
        ),
      ),
    );
  }

  void _openCreatePlanModal() {
    ServicePlanEditorModal.show(
      context,
      onSave: (newPlan) {
        _service.createPlan(newPlan);
        GlassSnackbar.show(
          context,
          type: SnackType.success,
          title: 'Plan Created',
          message: '"${newPlan.title}" is now active.',
        );
      },
    );
  }

  void _openEditPlanModal(ServicePlan plan) {
    ServicePlanEditorModal.show(
      context,
      initialPlan: plan,
      onSave: (updated) {
        _service.updatePlan(updated);
        GlassSnackbar.show(
          context,
          type: SnackType.info,
          title: 'Plan Updated',
          message: 'Service details updated.',
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final isDark = context.isDark;
    final plan = _service.activePlan;

    final cues = plan?.items ?? [];
    if (_selectedCueIndex >= cues.length && cues.isNotEmpty) {
      _selectedCueIndex = cues.length - 1;
    }
    final selectedCue = cues.isNotEmpty && _selectedCueIndex < cues.length
        ? cues[_selectedCueIndex]
        : null;

    final totalMinutes = plan?.totalDurationMinutes ?? 0;
    final completedCount = plan?.completedCount ?? 0;
    final totalCount = cues.length;

    // Shortcuts only bind while this workspace is active. Before the
    // isActive gate, this Focus(autofocus: true) grabbed primary focus even
    // while the tab sat hidden inside the IndexedStack — pressing Enter in
    // the scriptures/songs workspace ALSO fired the selected schedule cue,
    // flashing a phantom Live badge on it.
    final content = CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.keyN, control: true):
            _openAddCueModal,
        const SingleActivator(LogicalKeyboardKey.pageDown): () {
          if (!_isTypingInField) _service.advanceCue();
        },
        const SingleActivator(LogicalKeyboardKey.pageUp): () {
          if (!_isTypingInField) _service.previousCue();
        },
        const SingleActivator(LogicalKeyboardKey.enter): () {
          if (selectedCue != null && !_isTypingInField) {
            _service.fireCue(selectedCue);
          }
        },
        const SingleActivator(LogicalKeyboardKey.numpadEnter): () {
          if (selectedCue != null && !_isTypingInField) {
            _service.fireCue(selectedCue);
          }
        },
        const SingleActivator(LogicalKeyboardKey.space): () {
          if (selectedCue != null && !_isTypingInField) {
            _service.fireCue(selectedCue);
          }
        },
        const SingleActivator(LogicalKeyboardKey.space, control: true): () {
          if (selectedCue != null && !_isTypingInField) {
            _service.fireCue(selectedCue);
          }
        },
        // ── Cue ops ────────────────────────────────────────────────────────
        // Deleting and reordering are the two things an operator does to a
        // run-sheet mid-service, and both had drag-or-right-click only.
        const SingleActivator(LogicalKeyboardKey.keyD, control: true): () {
          if (selectedCue != null && !_isTypingInField) {
            _duplicateCue(selectedCue);
          }
        },
        const SingleActivator(LogicalKeyboardKey.arrowUp, alt: true): () {
          if (!_isTypingInField) _nudgeSelectedCue(-1);
        },
        const SingleActivator(LogicalKeyboardKey.arrowDown, alt: true): () {
          if (!_isTypingInField) _nudgeSelectedCue(1);
        },
        const SingleActivator(LogicalKeyboardKey.delete): _deleteSelectedCue,
        const SingleActivator(LogicalKeyboardKey.backspace):
            _deleteSelectedCue,
      },
      child: Focus(
        autofocus: widget.isActive,
        child: Column(
          children: [
            // ── Top Header Toolbar ──────────────────────────────────────────
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              decoration: BoxDecoration(
                color: colors.surface.withAlpha(isDark ? 90 : 130),
                borderRadius: BorderRadius.circular(14),
                border: Border.all(
                  color: colors.border.withAlpha(isDark ? 30 : 20),
                ),
              ),
              child: Row(
                children: [
                  // Plan Selector Dropdown
                  Icon(
                    Icons.format_list_numbered_rounded,
                    size: 18,
                    color: colors.primary,
                  ),
                  const SizedBox(width: 8),
                  if (_service.plans.isNotEmpty)
                    Container(
                      constraints: const BoxConstraints(maxWidth: 220),
                      child: GlassSelect<String>(
                        value: plan?.id ?? _service.plans.first.id,
                        items: _service.plans
                            .map(
                              (p) =>
                                  GlassSelectItem(value: p.id, label: p.title),
                            )
                            .toList(),
                        onChanged: (id) {
                          if (id != null) _service.selectPlan(id);
                        },
                      ),
                    ),
                  const SizedBox(width: 8),

                  // Plan Management Action Buttons
                  GlassIconButton(
                    icon: Icons.add_rounded,
                    size: 32,
                    iconSize: 16,
                    tooltip: 'New Service Plan',
                    onPressed: _openCreatePlanModal,
                  ),
                  const SizedBox(width: 4),
                  if (plan != null) ...[
                    GlassIconButton(
                      icon: Icons.edit_calendar_outlined,
                      size: 32,
                      iconSize: 15,
                      tooltip: 'Edit Plan Info & Theme',
                      onPressed: () => _openEditPlanModal(plan),
                    ),
                    const SizedBox(width: 4),
                    GlassIconButton(
                      // Not the copy glyph: "copy" reads as clipboard, and this
                      // makes a second, independently editable plan.
                      icon: Icons.control_point_duplicate,
                      size: 32,
                      iconSize: 14,
                      tooltip: 'Duplicate Plan',
                      onPressed: () => _service.duplicatePlan(plan.id),
                    ),
                    const SizedBox(width: 4),
                    GlassIconButton(
                      icon: Icons.delete_outline,
                      size: 32,
                      iconSize: 15,
                      tooltip: 'Delete Plan',
                      iconColor: colors.roseDanger,
                      onPressed: () => _confirmDeletePlan(plan),
                    ),
                  ],

                  const SizedBox(width: 12),

                  // The stats cluster takes whatever room the plan controls
                  // leave: flush right when there is space, side-scrolling
                  // when there is not. A bare Spacer here overflowed the
                  // toolbar by 125px as soon as the totals badge and the run
                  // clock were both on screen at once.
                  Flexible(
                    child: Align(
                      alignment: Alignment.centerRight,
                      child: SingleChildScrollView(
                        scrollDirection: Axis.horizontal,
                        // Reverse: the Add Item button is the one control that
                        // must stay reachable, so show the tail first.
                        reverse: true,
                        child: _RunSheetHeaderCluster(
                          totalMinutes: totalMinutes,
                          completedCount: completedCount,
                          totalCount: totalCount,
                          remainingMinutes:
                              plan?.remainingDurationMinutes ?? 0,
                          onAddItem: _openAddCueModal,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),

            const SizedBox(height: 10),

            // ── Main Workspace Body (Run-Sheet + Inspector) ───────────────────
            Expanded(
              child: Container(
                decoration: BoxDecoration(
                  color: colors.surface.withAlpha(isDark ? 60 : 90),
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(
                    color: colors.border.withAlpha(isDark ? 30 : 20),
                  ),
                ),
                clipBehavior: Clip.antiAlias,
                child: Row(
                  children: [
                    // Left/Center: Reorderable Run-Sheet List
                    Expanded(
                      child: cues.isEmpty
                          ? Center(
                              child: Column(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  const MediaEmptyState(
                                    icon: Icons.format_list_numbered_rounded,
                                    title: 'Empty Service Plan',
                                    subtitle:
                                        'Add songs, scriptures, countdowns, and cues to structure your service.',
                                  ),
                                  const SizedBox(height: 16),
                                  GlassButton(
                                    label: 'Add First Item',
                                    isPrimary: true,
                                    icon: const Icon(
                                      Icons.add_rounded,
                                      size: 15,
                                    ),
                                    onPressed: _openAddCueModal,
                                  ),
                                ],
                              ),
                            )
                          : Column(
                              children: [
                                // Run-sheet column header
                                Padding(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 16,
                                    vertical: 10,
                                  ),
                                  child: Row(
                                    children: [
                                      const SectionLabel('SERVICE RUN-SHEET'),
                                      const SizedBox(width: 8),
                                      Text(
                                        '(${cues.length} cues • Drag to reorder)',
                                        style: OutfitStyle.get(
                                          fontSize: 11,
                                          color: colors.textSecondary,
                                        ),
                                      ),
                                      const Spacer(),
                                      if (plan?.theme.isNotEmpty == true)
                                        Flexible(
                                          child: Container(
                                            padding: const EdgeInsets.symmetric(
                                              horizontal: 8,
                                              vertical: 2.5,
                                            ),
                                            decoration: BoxDecoration(
                                              color: colors.primary.withAlpha(
                                                isDark ? 35 : 25,
                                              ),
                                              borderRadius:
                                                  BorderRadius.circular(5),
                                            ),
                                            child: Text(
                                              'Theme: ${plan!.theme}',
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                              style: OutfitStyle.get(
                                                fontSize: 11,
                                                fontWeight: FontWeight.w600,
                                                color: colors.primary,
                                              ),
                                            ),
                                          ),
                                        ),
                                    ],
                                  ),
                                ),
                                const Divider(height: 1),

                                // Scrollable Cues List
                                Expanded(
                                  child: ReorderableListView.builder(
                                    buildDefaultDragHandles: false,
                                    padding: const EdgeInsets.all(12),
                                    itemCount: cues.length,
                                    onReorderItem: (oldIndex, newIndex) =>
                                        _service.moveCue(oldIndex, newIndex),
                                    itemBuilder: (context, index) {
                                      final item = cues[index];
                                      final isSelected =
                                          _selectedCueIndex == index;
                                      final isLive = _service.isCueLive(
                                        item,
                                        _displaySync.state,
                                      );

                                      return ServiceCueCard(
                                        key: ValueKey(item.id),
                                        index: index,
                                        item: item,
                                        isSelected: isSelected,
                                        isLive: isLive,
                                        onSelect: () {
                                          setState(
                                            () => _selectedCueIndex = index,
                                          );
                                          _service.jumpToCue(index);
                                        },
                                        onDoubleTap: () {
                                          setState(
                                            () => _selectedCueIndex = index,
                                          );
                                          _service.fireCue(item);
                                        },
                                        onToggleCompleted: () => _service
                                            .toggleCueCompleted(item.id),
                                        onEdit: () => _openEditCueModal(item),
                                        onDuplicate: () => _duplicateCue(item),
                                        onDelete: () => _confirmDeleteCue(item),
                                      );
                                    },
                                  ),
                                ),
                              ],
                            ),
                    ),

                    // Right: Inspector Pane
                    ServiceInspectorPane(
                      cue: selectedCue,
                      cueIndex: _selectedCueIndex,
                      totalCues: cues.length,
                      isLive:
                          selectedCue != null &&
                          _service.isCueLive(selectedCue, _displaySync.state),
                      onFireLive: () {
                        if (selectedCue != null) {
                          _service.fireCue(selectedCue);
                        }
                      },
                      onPrevCue: () {
                        if (_selectedCueIndex > 0) {
                          setState(() => _selectedCueIndex--);
                          _service.previousCue();
                        }
                      },
                      onNextCue: () {
                        if (_selectedCueIndex < cues.length - 1) {
                          setState(() => _selectedCueIndex++);
                          _service.advanceCue();
                        }
                      },
                      onUpdateNotes: (notes) {
                        if (selectedCue != null) {
                          _service.updateCueNotes(selectedCue.id, notes);
                        }
                      },
                      onUpdateCue: (updated) {
                        _service.updateCue(updated);
                      },
                      onDuplicate: selectedCue == null
                          ? null
                          : () => _duplicateCue(selectedCue),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );

    // When inactive (hidden IndexedStack tab) the whole subtree is
    // unfocusable, so Enter/Space/PageUp/PageDown fall through to the active
    // workspace's handler and the run-sheet can never steal them.
    return FocusScope(canRequestFocus: widget.isActive, child: content);
  }
}

/// The glass chip the run-sheet header groups its stats in — one definition so
/// the totals, the progress count and the clock cannot drift apart.
class _HeaderBadge extends StatelessWidget {
  final Widget child;
  final bool isDark;

  const _HeaderBadge({required this.child, required this.isDark});

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: colors.surface.withAlpha(isDark ? 110 : 150),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(
          color: colors.border.withAlpha(isDark ? 30 : 20),
        ),
      ),
      child: child,
    );
  }
}

/// The right-hand end of the run-sheet toolbar: planned total, progress,
/// projected finish, and the primary Add Item action.
///
/// Pulled out of the toolbar Row so the row can hand this group the leftover
/// width and let it side-scroll, without re-indenting the badge internals
/// inside that wrapper.
class _RunSheetHeaderCluster extends StatelessWidget {
  final int totalMinutes;
  final int completedCount;
  final int totalCount;
  final int remainingMinutes;
  final VoidCallback onAddItem;

  const _RunSheetHeaderCluster({
    required this.totalMinutes,
    required this.completedCount,
    required this.totalCount,
    required this.remainingMinutes,
    required this.onAddItem,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final isDark = context.isDark;

    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        // Service Timeline Stats: planned time, progress, and where the clock
        // says this service is heading.
        _HeaderBadge(
          isDark: isDark,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.schedule_rounded, size: 13, color: colors.goldPrimary),
              const SizedBox(width: 5),
              Text(
                'Total: ${totalMinutes ~/ 60 > 0 ? '${totalMinutes ~/ 60}h ' : ''}${totalMinutes % 60}m',
                style: OutfitStyle.get(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w700,
                  color: colors.foreground,
                ),
              ),
              const SizedBox(width: 10),
              Container(
                width: 1,
                height: 12,
                color: colors.border.withAlpha(60),
              ),
              const SizedBox(width: 10),
              Icon(
                Icons.check_circle_outline_rounded,
                size: 13,
                color: colors.emeraldLive,
              ),
              const SizedBox(width: 5),
              Text(
                '$completedCount / $totalCount done',
                style: OutfitStyle.get(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w600,
                  color: colors.textSecondary,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(width: 8),
        _HeaderBadge(
          isDark: isDark,
          child: ServiceRunClock(remainingMinutes: remainingMinutes),
        ),
        const SizedBox(width: 12),

        // + Add Cue Button (Primary FAB)
        GlassButton(
          label: 'Add Item',
          isPrimary: true,
          icon: const Icon(Icons.add_rounded, size: 16),
          onPressed: onAddItem,
        ),
      ],
    );
  }
}

