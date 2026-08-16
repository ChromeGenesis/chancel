import 'package:flutter/material.dart';
import '../services/theme_service.dart';

/// Lightweight, high-performance ambient sanctuary background.
/// Uses layered radial gradient orbs behind translucent containers to achieve
/// stunning visual glass depth with ZERO expensive [BackdropFilter] or CPU/GPU blur overhead.
class SanctuaryBackground extends StatelessWidget {
  final Widget child;
  final Color? backgroundColor;

  const SanctuaryBackground({
    super.key,
    required this.child,
    this.backgroundColor,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final isDark = context.isDark;

    return Container(
      color: backgroundColor ?? colors.scaffoldBackground,
      child: Stack(
        fit: StackFit.expand,
        children: [
          // 1. Top-right Amber/Gold Ambient Glow Orb
          Positioned(
            top: -120,
            right: -100,
            child: IgnorePointer(
              child: Container(
                width: 480,
                height: 480,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: RadialGradient(
                    colors: [
                      isDark
                          ? colors.goldPrimary.withAlpha(35)
                          : colors.goldPrimary.withAlpha(20),
                      colors.goldPrimary.withAlpha(0),
                    ],
                    stops: const [0.0, 1.0],
                  ),
                ),
              ),
            ),
          ),

          // 2. Bottom-left Indigo/Sapphire Ambient Glow Orb
          Positioned(
            bottom: -80,
            left: -80,
            child: IgnorePointer(
              child: Container(
                width: 420,
                height: 420,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: RadialGradient(
                    colors: [
                      isDark
                          ? const Color(0xFF312E81).withAlpha(45)
                          : const Color(0xFF3B82F6).withAlpha(20),
                      const Color(0xFF312E81).withAlpha(0),
                    ],
                    stops: const [0.0, 1.0],
                  ),
                ),
              ),
            ),
          ),

          // 3. Center Subtle Emerald Grace Whisper
          Positioned(
            top: 220,
            left: 240,
            child: IgnorePointer(
              child: Container(
                width: 320,
                height: 320,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: RadialGradient(
                    colors: [
                      isDark
                          ? colors.emeraldLive.withAlpha(18)
                          : colors.emeraldLive.withAlpha(10),
                      colors.emeraldLive.withAlpha(0),
                    ],
                    stops: const [0.0, 1.0],
                  ),
                ),
              ),
            ),
          ),

          // 4. Foreground Interactive UI
          child,
        ],
      ),
    );
  }
}
