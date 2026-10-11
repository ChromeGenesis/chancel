import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../models/models.dart';
import '../../services/alert_templates.dart';
import '../../services/countdown_templates.dart';
import '../../services/display_sync.dart';
import '../../services/splash_templates.dart';
import '../../services/theme_service.dart';
import '../../widgets/alert_editor_modal.dart';
import '../../widgets/countdown_editor_modal.dart';
import '../../widgets/glass_widgets.dart';
import '../../widgets/splash/splash_editor_modal.dart';
import 'media/media_alerts_deck.dart';
import 'media/media_countdowns_deck.dart';
import 'media/media_splash_deck.dart';
import 'media/media_tab_bar.dart';

/// The Service Deck's sub-tabs. Public so the console can *reveal* the right
/// one (F7 on a live countdown must not land on the splash tab just because
/// it happens to be the deck's default).
enum ServiceDeckTab { templates, countdowns, alerts }

class ServiceDeckView extends StatefulWidget {
  final VoidCallback onRefresh;
  final FocusNode? searchFocusNode;

  const ServiceDeckView({
    super.key,
    required this.onRefresh,
    this.searchFocusNode,
  });

  @override
  State<ServiceDeckView> createState() => ServiceDeckViewState();
}

class ServiceDeckViewState extends State<ServiceDeckView> {
  ServiceDeckTab _activeTab = ServiceDeckTab.templates;

  /// Shows [tab], used by the console's reveal action (F7) to open the deck
  /// directly on the live item's own tab instead of the default one.
  void selectTab(ServiceDeckTab tab) {
    if (_activeTab != tab) setState(() => _activeTab = tab);
  }

  void _triggerPrimaryAction() {
    switch (_activeTab) {
      case ServiceDeckTab.templates:
        final store = SplashTemplateStore.instance;
        final active =
            store.byId(DisplaySyncService.instance.state.churchSplash.id) ??
            (store.templates.isNotEmpty ? store.templates.first : null);
        SplashEditorModal.show(
          context,
          initialSplash: active ?? ChurchSplashInfo(),
          title: 'New Splash Template',
          onSave: (splash) async {
            await store.addTemplate(splash);
          },
        );
        break;
      case ServiceDeckTab.countdowns:
        CountdownEditorModal.show(
          context,
          // Both actions persist first: a countdown the operator just spent
          // time on must survive leaving the deck, whether or not it also went
          // on air. New countdowns previously only reached the projector and
          // were discarded, so they never even appeared as a card.
          onSave: (item) async {
            await CountdownTemplateStore.instance.updateTemplate(item);
          },
          onSaveAndBroadcast: (item) async {
            await CountdownTemplateStore.instance.updateTemplate(item);
            // These fire after the dialog has already popped, so the deck
            // itself may be gone by the time the write lands.
            if (!mounted) return;
            final readyItem = item.copyWith(
              remainingSeconds: item.totalSeconds,
              isRunning: true,
              targetEpochMs: countdownTargetEpochMs(
                remainingSeconds: item.totalSeconds,
              ),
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
      case ServiceDeckTab.alerts:
        AlertEditorModal.show(
          context,
          // Persist first, same as the countdown FAB: a new alert must survive
          // leaving the deck even when the operator only wants it saved.
          onSave: (item) async {
            await AlertTemplateStore.instance.updateTemplate(item);
          },
          onSaveAndBroadcast: (item) async {
            await AlertTemplateStore.instance.updateTemplate(item);
            if (!mounted) return;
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
      ServiceDeckTab.templates => (
        'New Template',
        Icons.add_to_photos_outlined,
        'Ctrl+N',
      ),
      ServiceDeckTab.countdowns => (
        'Custom Countdown',
        Icons.add_alarm_outlined,
        'Ctrl+N',
      ),
      ServiceDeckTab.alerts => (
        'New Alert',
        Icons.campaign_outlined,
        'Ctrl+N',
      ),
    };

    final (headerIcon, headerText) = switch (_activeTab) {
      ServiceDeckTab.templates => (
        Icons.flare_rounded,
        'Church splash screen & broadcast identity presets',
      ),
      ServiceDeckTab.countdowns => (
        Icons.timer_outlined,
        'Pre-service countdown clocks & sermon timers synchronized live',
      ),
      ServiceDeckTab.alerts => (
        Icons.campaign_outlined,
        'Live lower-third marquee tickers, nursery calls & urgent church notices',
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
                GlassTabBarShell(
                  children: [
                    MediaTabButton(
                      icon: Icons.flare_rounded,
                      label: 'Splash',
                      isActive: _activeTab == ServiceDeckTab.templates,
                      onTap: () => setState(
                        () => _activeTab = ServiceDeckTab.templates,
                      ),
                    ),
                    const SizedBox(width: 4),
                    MediaTabButton(
                      icon: Icons.timer_outlined,
                      label: 'Countdowns',
                      isActive: _activeTab == ServiceDeckTab.countdowns,
                      onTap: () => setState(
                        () => _activeTab = ServiceDeckTab.countdowns,
                      ),
                    ),
                    const SizedBox(width: 4),
                    MediaTabButton(
                      icon: Icons.campaign_outlined,
                      label: 'Alerts',
                      isActive: _activeTab == ServiceDeckTab.alerts,
                      onTap: () => setState(
                        () => _activeTab = ServiceDeckTab.alerts,
                      ),
                    ),
                  ],
                ),

                // ── Context Header / Sub-toggles ──────────────────────────────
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

                const SizedBox(height: 10),

                // ── Content area ──────────────────────────────────────────────
                Expanded(
                  child: IndexedStack(
                    index: _activeTab.index,
                    children: [
                      const MediaSplashDeck(),
                      const MediaCountdownsDeck(),
                      MediaAlertsDeck(
                        searchFocusNode: widget.searchFocusNode,
                      ),
                    ],
                  ),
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
