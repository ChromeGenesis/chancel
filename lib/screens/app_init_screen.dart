import 'dart:async';

import 'package:flutter/material.dart';

import '../models/models.dart';
import '../services/backup_service.dart';
import '../services/bible_engine.dart';
import '../services/settings_service.dart';
import '../services/companion_service.dart';
import '../services/database/app_database.dart';
import '../services/display_service.dart';
import '../services/display_sync.dart';
import '../services/extension_service.dart';
import '../services/media_engine.dart';
import '../services/service_order_service.dart';
import '../services/song_engine.dart';
import '../services/theme_service.dart';
import '../widgets/glass_widgets.dart';

/// Clean, responsive setup initialization screen shown on app launch to prepare
/// offline SQLite databases, worship libraries, and projection engines.
class AppInitScreen extends StatefulWidget {
  final VoidCallback onReady;

  const AppInitScreen({super.key, required this.onReady});

  @override
  State<AppInitScreen> createState() => _AppInitScreenState();
}

class _AppInitScreenState extends State<AppInitScreen>
    with SingleTickerProviderStateMixin {
  late final AnimationController _pulseController;
  late final Animation<double> _fadeAnimation;

  String _statusText = 'Starting Chancel engines...';
  double _progress = 0.1;

  @override
  void initState() {
    super.initState();
    _pulseController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1200),
    )..repeat(reverse: true);

    _fadeAnimation = CurvedAnimation(
      parent: _pulseController,
      curve: Curves.easeInOut,
    );

    _runStartupSequence();
  }

  @override
  void dispose() {
    _pulseController.dispose();
    super.dispose();
  }

  Future<void> _runStartupSequence() async {
    try {
      // Step 1: SQLite AppDatabase (other engines read from it)
      setState(() {
        _statusText = 'Mounting SQLite Application Database...';
        _progress = 0.25;
      });
      await AppDatabase.instance.init();

      // Steps 2-4 run concurrently: the song library, scripture engine, and
      // display/service/media decks are independent of each other, so the
      // wall-clock startup cost is the slowest engine, not their sum.
      setState(() {
        _statusText = 'Loading Worship Songs, Scriptures & Decks...';
        _progress = 0.55;
      });
      await Future.wait([
        SongEngine.instance.init(),
        // Warm the translation the operator will actually see, not a
        // hard-coded KJV that the console then has to prewarm again.
        BibleEngine.preWarmTranslations(
          priority: BibleEngine.displayTranslationCode(
            SettingsService.instance.defaultTranslation,
          ),
        ),
        DisplayService.instance.init(),
        ServiceOrderService.instance.init(),
        MediaEngine.instance.init(),
        ExtensionService.instance.init(),
      ]);

      // A song restored from the last session carries only its persisted
      // slide. Resolve its lyrics now so the Live Monitor next-slide peek and
      // the remote slide strip work without re-selecting the song.
      final restored = DisplaySyncService.instance.liveState;
      final restoredSongId = restored.contentType == ContentType.song
          ? restored.activeSongSlide?.songId
          : null;
      if (restoredSongId != null) {
        try {
          final song = SongEngine.instance.getSongById(restoredSongId);
          if (song != null && song.sections.isEmpty) {
            await SongEngine.instance.resolveForDisplay(song);
          }
        } catch (_) {}
      }

      // The companion is optional and local. Starting it here means the
      // operator does not have to open a dialog after every launch when it was
      // left enabled; failures are surfaced in the modal, never at startup.
      await CompanionService.instance.init();

      // Daily backup runs in the background after the engines are open; a
      // slow backup must never delay the sanctuary workspace.
      unawaited(BackupService.instance.maybeAutoBackup());

      setState(() {
        _statusText = 'Sanctuary Workspace Ready';
        _progress = 1.0;
      });

      // Let the ready state paint a frame before revealing the workspace.
      await Future.delayed(const Duration(milliseconds: 50));
      if (mounted) {
        widget.onReady();
      }
    } catch (e) {
      setState(() {
        _statusText = 'Ready (Starting with offline fallback)';
      });
      if (mounted) {
        widget.onReady();
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final isDark = context.isDark;

    return Scaffold(
      backgroundColor: colors.background,
      body: Center(
        child: Container(
          width: 440,
          padding: const EdgeInsets.symmetric(horizontal: 32, vertical: 36),
          decoration: BoxDecoration(
            color: colors.surface.withAlpha(isDark ? 160 : 210),
            borderRadius: BorderRadius.circular(20),
            border: Border.all(
              color: colors.border.withAlpha(isDark ? 50 : 35),
              width: 1.2,
            ),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withAlpha(isDark ? 90 : 30),
                blurRadius: 32,
                offset: const Offset(0, 8),
              ),
            ],
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              // The real Chancel mark, not a generic church glyph.
              AnimatedBuilder(
                animation: _fadeAnimation,
                child: const ChancelLogo(size: 78, radius: 20, glow: false),
                builder: (context, child) {
                  return Container(
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(20),
                      boxShadow: [
                        BoxShadow(
                          color: colors.goldGlow.withAlpha(
                            (70 + (40 * _fadeAnimation.value)).toInt(),
                          ),
                          blurRadius: 20 + (10 * _fadeAnimation.value),
                          spreadRadius: 2,
                        ),
                      ],
                    ),
                    child: child,
                  );
                },
              ),
              const SizedBox(height: 20),

              // Title lockup
              Row(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  Text(
                    'CHANCEL',
                    style: OutfitStyle.get(
                      fontSize: 22,
                      fontWeight: FontWeight.w900,
                      letterSpacing: 3.2,
                      color: colors.foreground,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 6,
                      vertical: 2,
                    ),
                    decoration: BoxDecoration(
                      color: colors.goldPrimary.withAlpha(30),
                      borderRadius: BorderRadius.circular(5),
                      border: Border.all(
                        color: colors.goldPrimary.withAlpha(90),
                      ),
                    ),
                    child: Text(
                      'LIVE',
                      style: OutfitStyle.get(
                        fontSize: 9,
                        fontWeight: FontWeight.w900,
                        letterSpacing: 1.4,
                        color: colors.goldPrimary,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 4),
              Text(
                'Sanctuary Projection & Worship System',
                style: OutfitStyle.get(
                  fontSize: 12,
                  fontWeight: FontWeight.w500,
                  color: colors.textSecondary,
                ),
              ),
              const SizedBox(height: 28),

              // Progress Bar
              ClipRRect(
                borderRadius: BorderRadius.circular(6),
                child: SizedBox(
                  height: 6,
                  child: LinearProgressIndicator(
                    value: _progress,
                    backgroundColor: colors.surface.withAlpha(
                      isDark ? 100 : 130,
                    ),
                    valueColor: AlwaysStoppedAnimation<Color>(
                      colors.goldPrimary,
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 14),

              // Dynamic Status Subtitle
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  SizedBox(
                    width: 12,
                    height: 12,
                    child: CircularProgressIndicator(
                      strokeWidth: 1.8,
                      valueColor: AlwaysStoppedAnimation<Color>(colors.primary),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Flexible(
                    child: Text(
                      _statusText,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: OutfitStyle.get(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w500,
                        color: colors.textSecondary,
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
