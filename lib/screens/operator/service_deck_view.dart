import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../services/display_sync.dart';
import '../../services/logo_photo_picker.dart';
import '../../services/logo_templates.dart';
import '../../services/media_engine.dart';
import '../../services/theme_service.dart';
import '../../widgets/countdown_editor_modal.dart';
import '../../widgets/glass_widgets.dart';
import '../../widgets/slide_editor_modal.dart';
import 'media/media_countdowns_deck.dart';
import 'media/media_library_grid.dart';
import 'media/media_logo_deck.dart';
import 'media/media_tab_bar.dart';

enum _ServiceDeckTab { templates, countdowns }

class ServiceDeckView extends StatefulWidget {
  final VoidCallback onRefresh;

  const ServiceDeckView({super.key, required this.onRefresh});

  @override
  State<ServiceDeckView> createState() => _ServiceDeckViewState();
}

class _ServiceDeckViewState extends State<ServiceDeckView> {
  _ServiceDeckTab _activeTab = _ServiceDeckTab.templates;

  /// Sub-toggle inside Templates: logos vs slides.
  bool _showLogos = true;

  /// Attaches a picked photo to the currently-applied logo template card.
  Future<void> _pickLogoPhoto() async {
    final path = await pickAndStoreLogoPhoto();
    if (path == null || !mounted) return;

    final store = LogoTemplateStore.instance;
    final displaySync = DisplaySyncService.instance;
    final active =
        store.byId(displaySync.state.churchLogo.id) ??
        (store.templates.isNotEmpty ? store.templates.first : null);
    if (active != null) {
      final updated = active.copyWith(imagePath: path);
      await store.updateTemplate(updated);
      displaySync.updateChurchLogo(updated);
      displaySync.showLogo();
    }
    MediaEngine.instance.addPhoto(path);
    if (mounted) {
      GlassSnackbar.show(
        context,
        type: SnackType.success,
        title: 'Emblem Photo Attached',
        message: 'Attached photo to active logo template.',
      );
    }
  }

  void _triggerPrimaryAction() {
    switch (_activeTab) {
      case _ServiceDeckTab.templates:
        if (_showLogos) {
          _pickLogoPhoto();
        } else {
          SlideEditorModal.show(
            context,
            onSlideSaved: widget.onRefresh,
          );
        }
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
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;

    final (fabLabel, fabIcon, fabShortcut) = switch (_activeTab) {
      _ServiceDeckTab.templates => _showLogos
          ? ('Add Photo', Icons.add_photo_alternate_outlined, 'Ctrl+N')
          : ('New Slide', Icons.add, 'Ctrl+N'),
      _ServiceDeckTab.countdowns => (
        'Custom Countdown',
        Icons.add_alarm_outlined,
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
                        icon: Icons.dashboard_customize_outlined,
                        label: 'Templates',
                        isActive: _activeTab == _ServiceDeckTab.templates,
                        onTap: () => setState(
                          () => _activeTab = _ServiceDeckTab.templates,
                        ),
                      ),
                      MediaTabButton(
                        icon: Icons.timer_outlined,
                        label: 'Countdowns',
                        isActive: _activeTab == _ServiceDeckTab.countdowns,
                        onTap: () => setState(
                          () => _activeTab = _ServiceDeckTab.countdowns,
                        ),
                      ),
                    ],
                  ),
                ),

                // ── Context Header / Sub-toggles ──────────────────────────────
                if (_activeTab == _ServiceDeckTab.templates) ...[
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      MediaSubToggle(
                        showLogos: _showLogos,
                        onChanged: (v) => setState(() => _showLogos = v),
                      ),
                      const SizedBox(width: 10),
                      Text(
                        _showLogos
                            ? 'Branded church identity & logo templates'
                            : 'Custom announcement and presentation slides',
                        style: GoogleFonts.outfit(
                          fontSize: 11,
                          color: colors.textSecondary,
                        ),
                      ),
                    ],
                  ),
                ] else if (_activeTab == _ServiceDeckTab.countdowns) ...[
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Icon(
                        Icons.timer_outlined,
                        size: 15,
                        color: colors.primary,
                      ),
                      const SizedBox(width: 6),
                      Text(
                        'Pre-service countdown clocks & sermon timers synchronized live',
                        style: GoogleFonts.outfit(
                          fontSize: 11.5,
                          color: colors.textSecondary,
                        ),
                      ),
                    ],
                  ),
                ],

                const SizedBox(height: 10),

                // ── Content area ──────────────────────────────────────────────
                Expanded(
                  child: switch (_activeTab) {
                    _ServiceDeckTab.templates =>
                      _showLogos
                          ? const MediaLogoDeck()
                          : MediaLibraryGrid(onRefresh: widget.onRefresh),
                    _ServiceDeckTab.countdowns => const MediaCountdownsDeck(),
                  },
                ),
              ],
            ),

            // ── Floating Action Button (FAB) ─────────────────────────────────
            Positioned(
              right: 14,
              bottom: 14,
              child: _ServiceDeckFab(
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

class _ServiceDeckFab extends StatefulWidget {
  final IconData icon;
  final String label;
  final String shortcut;
  final VoidCallback onPressed;

  const _ServiceDeckFab({
    required this.icon,
    required this.label,
    required this.shortcut,
    required this.onPressed,
  });

  @override
  State<_ServiceDeckFab> createState() => _ServiceDeckFabState();
}

class _ServiceDeckFabState extends State<_ServiceDeckFab> {
  bool _isHovered = false;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;

    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _isHovered = true),
      onExit: (_) => setState(() => _isHovered = false),
      child: GestureDetector(
        onTap: widget.onPressed,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          curve: Curves.easeOutCubic,
          height: 42,
          padding: const EdgeInsets.symmetric(horizontal: 14),
          decoration: BoxDecoration(
            color: _isHovered ? colors.textGold : colors.primary,
            borderRadius: BorderRadius.circular(21),
            border: Border.all(color: colors.primary, width: 1.2),
            boxShadow: [
              BoxShadow(
                color: colors.goldGlow,
                blurRadius: _isHovered ? 16 : 10,
                offset: const Offset(0, 4),
              ),
              BoxShadow(
                color: Colors.black.withAlpha(90),
                blurRadius: 6,
                offset: const Offset(0, 2),
              ),
            ],
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(widget.icon, size: 17, color: const Color(0xFF0A0A0A)),
              const SizedBox(width: 8),
              Text(
                widget.label,
                style: GoogleFonts.outfit(
                  fontSize: 12.5,
                  fontWeight: FontWeight.bold,
                  color: const Color(0xFF0A0A0A),
                  letterSpacing: 0.2,
                ),
              ),
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 6,
                  vertical: 2.5,
                ),
                decoration: BoxDecoration(
                  color: Colors.black.withAlpha(45),
                  borderRadius: BorderRadius.circular(5),
                  border: Border.all(
                    color: Colors.black.withAlpha(50),
                    width: 0.9,
                  ),
                ),
                child: Text(
                  widget.shortcut,
                  style: GoogleFonts.outfit(
                    fontSize: 10.5,
                    fontWeight: FontWeight.w800,
                    color: const Color(0xFF0A0A0A),
                    letterSpacing: 0.4,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
