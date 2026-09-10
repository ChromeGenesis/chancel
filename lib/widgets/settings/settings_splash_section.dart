import 'package:flutter/material.dart';

import '../../services/display_sync.dart';
import '../../services/splash_templates.dart';
import '../../services/theme_service.dart';
import '../splash/church_splash_view.dart';
import '../glass_widgets.dart';
import '../splash/splash_editor_modal.dart';

/// Settings section for configuring the church splash screen / emblem identity.
class SettingsSplashSection extends StatelessWidget {
  const SettingsSplashSection({super.key});

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final displaySync = DisplaySyncService.instance;
    final splash = displaySync.state.churchSplash;
    final style = splashTemplateById(splash.template);

    return GlassMorphicCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.flare_rounded, color: colors.goldPrimary, size: 18),
              const SizedBox(width: 8),
              Text(
                'Church Splash Screen',
                style: OutfitStyle.get(
                  fontSize: 15,
                  fontWeight: FontWeight.bold,
                  color: colors.foreground,
                ),
              ),
              const Spacer(),
              GlassButton(
                icon: const Icon(Icons.edit, size: 14),
                label: 'Edit Splash',
                isPrimary: true,
                onPressed: () {
                  SplashEditorModal.show(
                    context,
                    initialSplash: splash,
                    title: 'Edit Splash Screen',
                    onSave: (edited) {
                      displaySync.updateChurchSplash(edited);
                    },
                  );
                },
              ),
            ],
          ),
          const SizedBox(height: 12),
          Container(
            width: double.infinity,
            height: 140,
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                colors: [Color(0xFF111827), Color(0xFF030712)],
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
              ),
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: Colors.white.withAlpha(20)),
            ),
            child: Center(
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: ChurchSplashView(
                    logo: splash,
                    fontFamily: 'segoe',
                    nameFontSize: 24,
                    taglineFontSize: 9,
                    emblemSize: 48,
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Text(
                'Current Style: ',
                style: OutfitStyle.get(
                  fontSize: 11,
                  color: colors.textSecondary,
                ),
              ),
              Text(
                style.label,
                style: OutfitStyle.get(
                  fontSize: 11,
                  fontWeight: FontWeight.bold,
                  color: colors.goldPrimary,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

typedef SettingsLogoSection = SettingsSplashSection;
