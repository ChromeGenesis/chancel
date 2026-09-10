import 'package:flutter/material.dart';

import '../../../../models/models.dart';
import '../../../../services/display_sync.dart';
import '../../../../services/splash_templates.dart';
import '../../../../services/theme_service.dart';
import '../../../../widgets/glass_widgets.dart';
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

        // Stepper Navigation Row
        Row(
          children: [
            // Previous Template Button
            Expanded(
              child: GlassButton(
                label: 'PREV',
                icon: const Icon(Icons.chevron_left, size: 14),
                padding: const EdgeInsets.symmetric(vertical: 6),
                fontSize: 10,
                onPressed: () {
                  if (templates.isEmpty) return;
                  final prevIdx =
                      (currentIndex - 1 + templates.length) % templates.length;
                  final target = templates[prevIdx];
                  displaySync.updateChurchSplash(target);
                  displaySync.showSplash();
                },
              ),
            ),
            const SizedBox(width: 6),
            // Next Template Button
            Expanded(
              child: GlassButton(
                label: 'NEXT',
                icon: const Icon(Icons.chevron_right, size: 14),
                padding: const EdgeInsets.symmetric(vertical: 6),
                fontSize: 10,
                isPrimary: true,
                onPressed: () {
                  if (templates.isEmpty) return;
                  final nextIdx = (currentIndex + 1) % templates.length;
                  final target = templates[nextIdx];
                  displaySync.updateChurchSplash(target);
                  displaySync.showSplash();
                },
              ),
            ),
          ],
        ),
      ],
    );
  }
}

typedef MonitorLogoDeck = MonitorSplashDeck;
