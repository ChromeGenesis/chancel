import 'package:flutter/material.dart';

import '../services/bible_engine.dart';
import '../services/database/app_database.dart';
import '../services/display_service.dart';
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

  String _statusText = 'Starting Rhema engines...';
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
      // Step 1: SQLite AppDatabase
      setState(() {
        _statusText = 'Mounting SQLite Application Database...';
        _progress = 0.25;
      });
      await AppDatabase.instance.init();

      // Step 2: Song Library & Custom Songs
      setState(() {
        _statusText = 'Loading Worship Songs & Hymns...';
        _progress = 0.50;
      });
      await SongEngine.instance.init();

      // Step 3: Bible Scripture Engine
      setState(() {
        _statusText = 'Indexing Scripture Translations...';
        _progress = 0.75;
      });
      await BibleEngine.preWarmTranslations(priority: 'KJV');

      // Step 4: Displays, Service Orders & Media Engine
      setState(() {
        _statusText = 'Preparing Displays, Order of Service & Media Decks...';
        _progress = 0.95;
      });
      await Future.wait([
        DisplayService.instance.init(),
        ServiceOrderService.instance.init(),
        MediaEngine.instance.init(),
      ]);

      setState(() {
        _statusText = 'Sanctuary Workspace Ready';
        _progress = 1.0;
      });

      // Smooth brief pause before revealing workspace
      await Future.delayed(const Duration(milliseconds: 200));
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
              // Animated Gold Emblem / Icon
              AnimatedBuilder(
                animation: _fadeAnimation,
                child: const Icon(
                  Icons.church_rounded,
                  size: 28,
                  color: Colors.black87,
                ),
                builder: (context, child) {
                  return Container(
                    width: 58,
                    height: 58,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      gradient: LinearGradient(
                        colors: [
                          colors.goldPrimary.withAlpha(220),
                          colors.goldGlow.withAlpha(160),
                        ],
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                      ),
                      boxShadow: [
                        BoxShadow(
                          color: colors.goldGlow.withAlpha(
                            (70 + (40 * _fadeAnimation.value)).toInt(),
                          ),
                          blurRadius: 16 + (8 * _fadeAnimation.value),
                          spreadRadius: 2,
                        ),
                      ],
                    ),
                    child: child,
                  );
                },
              ),
              const SizedBox(height: 20),

              // Title
              Text(
                'RHEMA LIVE',
                style: OutfitStyle.get(
                  fontSize: 18,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 2.2,
                  color: colors.foreground,
                ),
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
