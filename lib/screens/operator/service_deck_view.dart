import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../services/display_sync.dart';
import '../../services/media_engine.dart';
import '../../services/splash_photo_picker.dart';
import '../../services/splash_templates.dart';
import '../../services/theme_service.dart';
import '../../widgets/alert_editor_modal.dart';
import '../../widgets/countdown_editor_modal.dart';
import '../../widgets/glass_widgets.dart';
import 'media/media_alerts_deck.dart';
import 'media/media_countdowns_deck.dart';
import 'media/media_splash_deck.dart';
import 'media/media_tab_bar.dart';

enum _ServiceDeckTab { templates, countdowns, alerts }

class ServiceDeckView extends StatefulWidget {
  final VoidCallback onRefresh;
  final FocusNode? searchFocusNode;

  const ServiceDeckView({
    super.key,
    required this.onRefresh,
    this.searchFocusNode,
  });

  @override
  State<ServiceDeckView> createState() => _ServiceDeckViewState();
}

class _ServiceDeckViewState extends State<ServiceDeckView> {
  _ServiceDeckTab _activeTab = _ServiceDeckTab.templates;

  /// Attaches a picked photo to the currently-applied splash template card.
  Future<void> _pickSplashPhoto() async {
    final path = await pickAndStoreSplashPhoto();
    if (path == null || !mounted) return;

    final store = SplashTemplateStore.instance;
    final displaySync = DisplaySyncService.instance;
    final active =
        store.byId(displaySync.state.churchSplash.id) ??
        (store.templates.isNotEmpty ? store.templates.first : null);
    if (active != null) {
      final updated = active.copyWith(imagePath: path);
      await store.updateTemplate(updated);
      displaySync.updateChurchSplash(updated);
      displaySync.showSplash();
    }
    MediaEngine.instance.addPhoto(path);
    if (mounted) {
      GlassSnackbar.show(
        context,
        type: SnackType.success,
        title: 'Splash Photo Attached',
        message: 'Attached photo to active splash template.',
      );
    }
  }

  void _triggerPrimaryAction() {
    switch (_activeTab) {
      case _ServiceDeckTab.templates:
        _pickSplashPhoto();
        break;
      case _ServiceDeckTab.countdowns:
        CountdownEditorModal.show(
          context,
          onSaveAndBroadcast: (item) {
            final remaining = item.totalSeconds;
            final targetEpoch =
                DateTime.now().millisecondsSinceEpoch + (remaining * 1000);
            final readyItem = item.copyWith(
              remainingSeconds: remaining,
              isRunning: true,
              targetEpochMs: targetEpoch,
            );
            DisplaySyncService.instance.setLiveCountdown(readyItem);
            GlassSnackbar.show(
              context,
              type: SnackType.success,
              title: 'Countdown Broadcast',
              message:
                  'Broadcasting "${item.title}" live (${item.totalSeconds ~/ 60}m).',
            );
          },
        );
        break;
      case _ServiceDeckTab.alerts:
        AlertEditorModal.show(
          context,
          onSaveAndBroadcast: (item) {
            DisplaySyncService.instance.setLiveAlert(item);
            GlassSnackbar.show(
              context,
              type: SnackType.success,
              title: 'Alert Broadcast Live',
              message:
                  'Lower-third ticker is now scrolling on the live projection.',
            );
          },
        );
        break;
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;

    final (fabLabel, fabIcon, fabShortcut) = switch (_activeTab) {
      _ServiceDeckTab.templates => (
        'Add Photo',
        Icons.add_photo_alternate_outlined,
        'Ctrl+N',
      ),
      _ServiceDeckTab.countdowns => (
        'Custom Countdown',
        Icons.add_alarm_outlined,
        'Ctrl+N',
      ),
      _ServiceDeckTab.alerts => (
        'New Alert',
        Icons.campaign_outlined,
        'Ctrl+N',
      ),
    };

    return CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.keyN, control: true):
            _triggerPrimaryAction,
      },
      child: Focus(
        autofocus: false,
        child: Stack(
          children: [
            Column(
              children: [
                // ── Tab bar ───────────────────────────────────────────────────
                Container(
                  padding: const EdgeInsets.all(4),
                  decoration: BoxDecoration(
                    color: colors.surface.withAlpha(context.isDark ? 80 : 120),
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(
                      color: colors.border.withAlpha(context.isDark ? 30 : 20),
                    ),
                  ),
                  child: Row(
                    children: [
                      MediaTabButton(
                        icon: Icons.flare_rounded,
                        label: 'Splash',
                        isActive: _activeTab == _ServiceDeckTab.templates,
                        onTap: () => setState(
                          () => _activeTab = _ServiceDeckTab.templates,
                        ),
                      ),
                      const SizedBox(width: 4),
                      MediaTabButton(
                        icon: Icons.timer_outlined,
                        label: 'Countdowns',
                        isActive: _activeTab == _ServiceDeckTab.countdowns,
                        onTap: () => setState(
                          () => _activeTab = _ServiceDeckTab.countdowns,
                        ),
                      ),
                      const SizedBox(width: 4),
                      MediaTabButton(
                        icon: Icons.campaign_outlined,
                        label: 'Alerts',
                        isActive: _activeTab == _ServiceDeckTab.alerts,
                        onTap: () => setState(
                          () => _activeTab = _ServiceDeckTab.alerts,
                        ),
                      ),
                    ],
                  ),
                ),

                // ── Context Header / Sub-toggles ──────────────────────────────
                Builder(
                  builder: (context) {
                    final (headerIcon, headerText) = switch (_activeTab) {
                      _ServiceDeckTab.templates => (
                        Icons.flare_rounded,
                        'Church splash screen & broadcast identity presets',
                      ),
                      _ServiceDeckTab.countdowns => (
                        Icons.timer_outlined,
                        'Pre-service countdown clocks & sermon timers synchronized live',
                      ),
                      _ServiceDeckTab.alerts => (
                        Icons.campaign_outlined,
                        'Live lower-third marquee tickers, nursery calls & urgent church notices',
                      ),
                    };

                    return Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const SizedBox(height: 10),
                        Row(
                          children: [
                            Icon(headerIcon, size: 15, color: colors.primary),
                            const SizedBox(width: 6),
                            Text(
                              headerText,
                              style: OutfitStyle.get(
                                fontSize: 11.5,
                                color: colors.textSecondary,
                              ),
                            ),
                          ],
                        ),
                      ],
                    );
                  },
                ),

                const SizedBox(height: 10),

                // ── Content area ──────────────────────────────────────────────
                Expanded(
                  child: switch (_activeTab) {
                    _ServiceDeckTab.templates => const MediaSplashDeck(),
                    _ServiceDeckTab.countdowns => const MediaCountdownsDeck(),
                    _ServiceDeckTab.alerts => MediaAlertsDeck(
                      searchFocusNode: widget.searchFocusNode,
                    ),
                  },
                ),
              ],
            ),

            // ── Floating Action Button (FAB) ─────────────────────────────────
            Positioned(
              right: 14,
              bottom: 14,
              child: DeckFab(
                icon: fabIcon,
                label: fabLabel,
                shortcut: fabShortcut,
                onPressed: _triggerPrimaryAction,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
