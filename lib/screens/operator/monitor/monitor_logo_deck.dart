import 'package:flutter/material.dart';

import '../../../../models/models.dart';
import '../../../../services/display_sync.dart';
import '../../../../services/logo_templates.dart';
import '../../../../services/theme_service.dart';
import '../../../../widgets/glass_widgets.dart';
import '../../../../widgets/logo_editor_modal.dart';

/// Church logo transport deck with template navigation and editing for the operator monitor.
class MonitorLogoDeck extends StatelessWidget {
  final DisplaySyncService displaySync;
  final DisplayState state;

  const MonitorLogoDeck({
    super.key,
    required this.displaySync,
    required this.state,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final store = LogoTemplateStore.instance;
    final currentLogo = state.churchLogo;
    final templates = store.templates;
    final activeTemplate = logoTemplateById(currentLogo.template);

    // Current index in template store
    int currentIndex = templates.indexWhere((t) => t.id == currentLogo.id);
    if (currentIndex == -1) {
      currentIndex =
          templates.indexWhere((t) => t.template == currentLogo.template);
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
                  Icon(Icons.church, size: 13, color: colors.goldPrimary),
                  const SizedBox(width: 5),
                  const SectionLabel(
                    'CHURCH LOGO',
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
                // Edit Logo Button
                Tooltip(
                  message: 'Edit Logo & Branding',
                  child: InkWell(
                    onTap: () {
                      final active = store.byId(currentLogo.id) ??
                          (store.templates.isNotEmpty
                              ? store.templates.first
                              : currentLogo);
                      LogoEditorModal.show(
                        context,
                        initialLogo: active,
                        title: 'Edit ${activeTemplate.label}',
                        onSave: (edited) async {
                          await store.updateTemplate(edited);
                          displaySync.updateChurchLogo(edited);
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
          currentLogo.name.isNotEmpty ? currentLogo.name : 'Sanctuary Church',
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: OutfitStyle.get(
            fontSize: 10.5,
            fontWeight: FontWeight.w600,
            color: colors.textPrimary,
          ),
        ),

        // Stepper Navigation Buttons (Prev Logo / Next Logo)
        Row(
          children: [
            Expanded(
              child: GlassButton(
                icon: const Icon(Icons.arrow_back, size: 13),
                label: 'Prev Logo',
                padding: const EdgeInsets.symmetric(vertical: 7),
                fontSize: 11,
                onPressed: displaySync.prevLogoTemplate,
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: GlassButton(
                icon: const Icon(Icons.arrow_forward, size: 13),
                label: 'Next Logo',
                padding: const EdgeInsets.symmetric(vertical: 7),
                fontSize: 11,
                isPrimary: true,
                onPressed: displaySync.nextLogoTemplate,
              ),
            ),
          ],
        ),
      ],
    );
  }
}
