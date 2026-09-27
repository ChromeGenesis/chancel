import 'package:flutter/material.dart';

import '../../../../models/models.dart';
import '../../../../services/display_sync.dart';
import '../../../../services/splash_templates.dart';
import '../../../../services/theme_service.dart';
import '../../../../widgets/glass_widgets.dart';
import '../../../widgets/splash/splash_ambient_animation.dart';
import '../../../widgets/splash/splash_editor_modal.dart';

/// Church splash transport deck with template navigation and editing for the operator monitor.
class MonitorSplashDeck extends StatelessWidget {
  final DisplaySyncService displaySync;
  final DisplayState state;

  const MonitorSplashDeck({
    super.key,
    required this.displaySync,
    required this.state,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final store = SplashTemplateStore.instance;
    final currentSplash = state.churchSplash;
    final templates = store.templates;
    final activeTemplate = splashTemplateById(currentSplash.template);

    // Current index in template store
    int currentIndex = templates.indexWhere((t) => t.id == currentSplash.id);
    if (currentIndex == -1) {
      currentIndex =
          templates.indexWhere((t) => t.template == currentSplash.template);
    }
    final int displayIdx = currentIndex != -1 ? currentIndex + 1 : 1;
    final int totalCount = templates.isNotEmpty ? templates.length : 1;

    return Column(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Header Row: Badge / Title + Edit button + Index
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Expanded(
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.flare_rounded, size: 13, color: colors.goldPrimary),
                  const SizedBox(width: 5),
                  const SectionLabel(
                    'CHURCH SPLASH',
                    fontSize: 9,
                    fontWeight: FontWeight.bold,
                    letterSpacing: 0.5,
                  ),
                  const SizedBox(width: 6),
                  Flexible(
                    child: PresetCategoryTag(
                      color: colors.goldPrimary,
                      label: activeTemplate.label,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 6),
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                // Edit Splash Button
                Tooltip(
                  message: 'Edit Splash Screen',
                  child: InkWell(
                    onTap: () {
                      final active = store.byId(currentSplash.id) ??
                          (store.templates.isNotEmpty
                              ? store.templates.first
                              : currentSplash);
                      SplashEditorModal.show(
                        context,
                        initialSplash: active,
                        title: 'Edit ${activeTemplate.label}',
                        onSave: (edited) async {
                          await store.updateTemplate(edited);
                          displaySync.updateChurchSplash(edited);
                        },
                      );
                    },
                    borderRadius: BorderRadius.circular(4),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 5,
                        vertical: 2,
                      ),
                      decoration: BoxDecoration(
                        color: colors.surface.withAlpha(
                          context.isDark ? 100 : 150,
                        ),
                        borderRadius: BorderRadius.circular(4),
                        border: Border.all(
                          color: colors.border.withAlpha(
                            context.isDark ? 40 : 25,
                          ),
                        ),
                      ),
                      child: Row(
                        children: [
                          Icon(
                            Icons.edit_outlined,
                            size: 10,
                            color: colors.textSecondary,
                          ),
                          const SizedBox(width: 3),
                          Text(
                            'Edit',
                            style: OutfitStyle.get(
                              fontSize: 9,
                              fontWeight: FontWeight.w600,
                              color: colors.textSecondary,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 6),
                Text(
                  '$displayIdx/$totalCount',
                  style: FiraCodeStyle.get(
                    fontSize: 9.5,
                    fontWeight: FontWeight.bold,
                    color: colors.goldPrimary,
                  ),
                ),
              ],
            ),
          ],
        ),

        // Subtitle snippet (Church name or tagline)
        Text(
          currentSplash.name.isNotEmpty ? currentSplash.name : 'Mcfan Sanctuary',
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: OutfitStyle.get(
            fontSize: 10.5,
            fontWeight: FontWeight.w600,
            color: colors.foreground,
          ),
        ),

        // Control Row: animation style + amount + template stepping in ONE
        // row, so the deck keeps its original 116px height. The dropdowns
        // are label-less (tooltips carry the meaning) and the steppers are
        // compact chevrons — hover any control for its description.
        // Everything commits straight to DisplaySyncService, so the live
        // monitor preview above reacts instantly.
        Builder(
          builder: (context) {
            final motionStyle = SplashMotionStyle.fromId(
              currentSplash.animation,
            );
            return Row(
              children: [
                Expanded(
                  flex: 3,
                  child: Tooltip(
                    message: 'Animation style',
                    child: GlassSelect<String>(
                      value: motionStyle.id,
                      prefixIcon: Icon(
                        Icons.animation,
                        size: 13,
                        color: colors.goldPrimary,
                      ),
                      items: SplashMotionStyle.values
                          .map(
                            (s) => GlassSelectItem(
                              value: s.id,
                              label: s.label,
                              subtitle: s.description,
                            ),
                          )
                          .toList(),
                      onChanged: (id) {
                        if (id == null) return;
                        displaySync.updateChurchSplash(
                          currentSplash.copyWith(animation: id),
                        );
                      },
                    ),
                  ),
                ),
                const SizedBox(width: 6),
                Expanded(
                  flex: 2,
                  child: Tooltip(
                    message: 'Animation amount: Off → Max',
                    child: GlassSelect<double>(
                      value: _snapAmount(currentSplash.animationIntensity),
                      items: const [
                        GlassSelectItem(value: 0.0, label: 'Off'),
                        GlassSelectItem(value: 0.5, label: 'Low'),
                        GlassSelectItem(value: 1.0, label: 'Med'),
                        GlassSelectItem(value: 1.6, label: 'High'),
                        GlassSelectItem(value: 2.2, label: 'Max'),
                      ],
                      onChanged: (v) {
                        if (v == null) return;
                        displaySync.updateChurchSplash(
                          currentSplash.copyWith(animationIntensity: v),
                        );
                      },
                    ),
                  ),
                ),
                const SizedBox(width: 6),
                GlassIconButton(
                  icon: Icons.chevron_left,
                  size: 32,
                  iconSize: 15,
                  tooltip: 'Previous template',
                      onPressed: () {
                        if (templates.isEmpty) return;
                        final prevIdx =
                            (currentIndex - 1 + templates.length) %
                            templates.length;
                        // Template switching changes the look; the motion
                        // style + amount are live operator choices and ride
                        // along so stepping never resets them.
                        final target = templates[prevIdx].copyWith(
                          animation: currentSplash.animation,
                          animationIntensity:
                              currentSplash.animationIntensity,
                        );
                        displaySync.updateChurchSplash(target);
                        displaySync.showSplash();
                      },
                ),
                const SizedBox(width: 6),
                GlassIconButton(
                  icon: Icons.chevron_right,
                  size: 32,
                  iconSize: 15,
                  isActive: true,
                  tooltip: 'Next template',
                      onPressed: () {
                        if (templates.isEmpty) return;
                        final nextIdx = (currentIndex + 1) % templates.length;
                        final target = templates[nextIdx].copyWith(
                          animation: currentSplash.animation,
                          animationIntensity:
                              currentSplash.animationIntensity,
                        );
                        displaySync.updateChurchSplash(target);
                        displaySync.showSplash();
                      },
                ),
              ],
            );
          },
        ),
      ],
    );
  }
}

/// Amount steps offered by the deck. Steps above 1.0 push the amplitude
/// past its reference (up to 2.2x at Max).
const _kAmountSteps = [0.0, 0.5, 1.0, 1.6, 2.2];

/// Snaps a stored amount to the nearest offered step. Needed because
/// [GlassSelect] falls back to its first item on an exact-match miss,
/// which would display "Off" for legacy 0.4/0.6/0.8 values.
double _snapAmount(double v) {
  var best = _kAmountSteps.first;
  for (final s in _kAmountSteps) {
    if ((v - s).abs() < (v - best).abs()) best = s;
  }
  return best;
}

typedef MonitorLogoDeck = MonitorSplashDeck;
