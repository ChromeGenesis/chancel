import 'package:flutter/material.dart';
import '../../widgets/shared/text_style_cache.dart';

class TvFullscreenButton extends StatelessWidget {
  final bool showControls;
  final bool isFullscreen;
  final VoidCallback onToggleFullscreen;

  const TvFullscreenButton({
    super.key,
    required this.showControls,
    required this.isFullscreen,
    required this.onToggleFullscreen,
  });

  @override
  Widget build(BuildContext context) {
    return Positioned(
      top: 8,
      right: 8,
      child: AnimatedOpacity(
        opacity: showControls ? 1.0 : 0.0,
        duration: const Duration(milliseconds: 200),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(12),
          clipBehavior: Clip.antiAlias,
          child: IconButton(
            tooltip: isFullscreen
                ? 'Exit Fullscreen (Esc / F11)'
                : 'Fullscreen (F11)',
            onPressed: onToggleFullscreen,
            icon: Icon(
              isFullscreen ? Icons.fullscreen_exit : Icons.fullscreen,
              color: Colors.white70,
            ),
            style: IconButton.styleFrom(
              backgroundColor: Colors.black54,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
                side: const BorderSide(color: Colors.white12),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class TvStandbyWatermark extends StatelessWidget {
  const TvStandbyWatermark({super.key});

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Opacity(
        opacity: 0.12,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.auto_awesome, size: 72, color: Colors.amber),
            const SizedBox(height: 16),
            Text(
              'MCFAN OUTREACH',
              style: OutfitStyle.get(
                fontSize: 20,
                letterSpacing: 6,
                fontWeight: FontWeight.bold,
                color: Colors.white,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
