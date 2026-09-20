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
        const SingleActivator(LogicalKeyboardKey.pageDown): () =>
            _service.advanceCue(),
        const SingleActivator(LogicalKeyboardKey.pageUp): () =>
            _service.previousCue(),
        const SingleActivator(LogicalKeyboardKey.enter): () {
          if (selectedCue != null) {
            _service.fireCue(selectedCue);
          }
        },
        const SingleActivator(LogicalKeyboardKey.numpadEnter): () {
          if (selectedCue != null) {
            _service.fireCue(selectedCue);
          }
        },
        const SingleActivator(LogicalKeyboardKey.space): () {
          if (selectedCue != null) {
            _service.fireCue(selectedCue);
          }
        },
        const SingleActivator(LogicalKeyboardKey.space, control: true): () {
          if (selectedCue != null) {
            _service.fireCue(selectedCue);
          }
        },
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
                      icon: Icons.copy_rounded,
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

                  const Spacer(),

                  // Service Timeline Stats Badges
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 5,
                    ),
                    decoration: BoxDecoration(
                      color: colors.surface.withAlpha(isDark ? 110 : 150),
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(
                        color: colors.border.withAlpha(isDark ? 30 : 20),
                      ),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.schedule_rounded,
                          size: 13,
                          color: colors.goldPrimary,
                        ),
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
                  const SizedBox(width: 12),

                  // + Add Cue Button (Primary FAB)
                  GlassButton(
                    label: 'Add Item',
                    isPrimary: true,
                    icon: const Icon(Icons.add_rounded, size: 16),
                    onPressed: _openAddCueModal,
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
                                        _service.reorderCues(
                                          oldIndex,
                                          newIndex,
                                        ),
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
