import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../models/models.dart';
import '../../services/display_sync.dart';
import '../../services/logo_templates.dart';
import '../../services/theme_service.dart';
import '../church_logo_view.dart';
import '../glass_widgets.dart';
import '../logo_editor_modal.dart';

class SettingsLogoSection extends StatelessWidget {
  const SettingsLogoSection({super.key});

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final isDark = context.isDark;
    final displaySync = DisplaySyncService.instance;
    final churchLogo = displaySync.state.churchLogo;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Container(
              width: 30,
              height: 30,
              decoration: BoxDecoration(
                color: colors.goldPrimary.withAlpha(40),
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: colors.goldPrimary.withAlpha(90)),
              ),
              child: Icon(Icons.church, color: colors.goldPrimary, size: 17),
            ),
            const SizedBox(width: 10),
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Church Logo & Branding',
                  style: GoogleFonts.outfit(
                    fontSize: 14,
                    fontWeight: FontWeight.bold,
                    color: isDark ? Colors.white : const Color(0xFF0F172A),
                  ),
                ),
                Text(
                  'Template, photo & name shown when you press LOGO (F4)',
                  style: GoogleFonts.outfit(
                    fontSize: 11,
                    color: isDark ? Colors.white60 : const Color(0xFF64748B),
                  ),
                ),
              ],
            ),
          ],
        ),
        const SizedBox(height: 10),
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: isDark
                ? Colors.black.withAlpha(120)
                : Colors.white.withAlpha(200),
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: colors.borderGlass, width: 1.0),
          ),
          child: Row(
            children: [
              // Mini preview of the current logo configuration.
              Container(
                width: 170,
                height: 100,
                decoration: BoxDecoration(
                  gradient: const LinearGradient(
                    colors: [Color(0xFF111827), Color(0xFF030712)],
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                  ),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: Colors.white.withAlpha(16)),
                ),
                child: Center(
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Padding(
                      padding: const EdgeInsets.all(10),
                      child: ChurchLogoView(
                        logo: churchLogo,
                        fontFamily: 'segoe',
                        nameFontSize: 16,
                        taglineFontSize: 6.5,
                        emblemSize: 30,
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      churchLogo.name,
                      style: GoogleFonts.outfit(
                        fontSize: 13,
                        fontWeight: FontWeight.bold,
                        color: isDark ? Colors.white : const Color(0xFF0F172A),
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      logoTemplateById(churchLogo.template).label,
                      style: GoogleFonts.outfit(
                        fontSize: 11,
                        color: colors.goldPrimary,
                      ),
                    ),
                    const SizedBox(height: 10),
                    GlassButton(
                      icon: const Icon(Icons.edit_outlined, size: 14),
                      label: 'Edit Logo…',
                      isPrimary: true,
                      onPressed: () {
                        final store = LogoTemplateStore.instance;
                        final active =
                            store.byId(churchLogo.id) ??
                            (store.templates.isNotEmpty
                                ? store.templates.first
                                : ChurchLogoInfo());
                        LogoEditorModal.show(
                          context,
                          initialLogo: active,
                          title: 'Edit Church Logo',
                          onSave: (logo) async {
                            await store.updateTemplate(logo);
                            displaySync.updateChurchLogo(logo);
                          },
                        );
                      },
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
