import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:screen_retriever/screen_retriever.dart';

import '../../services/display_service.dart';
import '../../services/theme_service.dart';
import '../../widgets/glass/glass_button.dart';
import '../../widgets/shared/glass_modal_shell.dart';
import '../../widgets/shared/text_style_cache.dart';

/// Modal dialog for choosing output projection screen, matching FreeShow UX.
class ChooseScreenDialog extends StatefulWidget {
  const ChooseScreenDialog({super.key});

  static Future<void> show(BuildContext context) {
    return showDialog<void>(
      context: context,
      barrierDismissible: true,
      barrierColor: Colors.black.withAlpha(160),
      builder: (ctx) => const ChooseScreenDialog(),
    );
  }

  @override
  State<ChooseScreenDialog> createState() => _ChooseScreenDialogState();
}

class _ChooseScreenDialogState extends State<ChooseScreenDialog> {
  final DisplayService _displayService = DisplayService.instance;
  bool _isManualOpen = false;

  late TextEditingController _xController;
  late TextEditingController _yController;
  late TextEditingController _wController;
  late TextEditingController _hController;

  @override
  void initState() {
    super.initState();
    final custom = _displayService.customCoordinates;
    final target = _displayService.selectedDisplay;
    final initialX = custom?.left ?? target?.visiblePosition?.dx ?? 0.0;
    final initialY = custom?.top ?? target?.visiblePosition?.dy ?? 0.0;
    final initialW = custom?.width ?? target?.size.width ?? 1920.0;
    final initialH = custom?.height ?? target?.size.height ?? 1080.0;

    _xController = TextEditingController(text: initialX.toInt().toString());
    _yController = TextEditingController(text: initialY.toInt().toString());
    _wController = TextEditingController(text: initialW.toInt().toString());
    _hController = TextEditingController(text: initialH.toInt().toString());

    _displayService.addListener(_onDisplayUpdate);
  }

  @override
  void dispose() {
    _displayService.removeListener(_onDisplayUpdate);
    _xController.dispose();
    _yController.dispose();
    _wController.dispose();
    _hController.dispose();
    super.dispose();
  }

  void _onDisplayUpdate() {
    if (mounted) setState(() {});
  }

  void _applyManualCoordinates() {
    final x = double.tryParse(_xController.text) ?? 0.0;
    final y = double.tryParse(_yController.text) ?? 0.0;
    final w = double.tryParse(_wController.text) ?? 1920.0;
    final h = double.tryParse(_hController.text) ?? 1080.0;
    _displayService.setCustomCoordinates(Rect.fromLTWH(x, y, w, h));
    setState(() => _isManualOpen = false);
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final isDark = context.isDark;
    final displays = _displayService.displays;
    final selectedDisplay = _displayService.selectedDisplay;
    final primary = _displayService.primaryDisplay;
    final isMulti = _displayService.isMultiScreen;
    final isSelectedPrimary = selectedDisplay != null &&
        primary != null &&
        selectedDisplay.id == primary.id;
    final showWarning = !isMulti || (isSelectedPrimary && !_displayService.hasCustomCoordinates);
    const amberColor = Color(0xFFF59E0B);
    const pinkAccent = Color(0xFFEC4899);

    return GlassModalShell(
      title: 'Choose screen',
      subtitle: 'Select output display for projector, TV, or live stream',
      icon: Icon(
        Icons.desktop_windows_rounded,
        size: 20,
        color: colors.goldPrimary,
      ),
      width: 620,
      maxHeight: 680,
      scrollable: true,
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // 1. Warning Notice (if only 1 screen detected or primary is selected)
          if (showWarning)
            Container(
              margin: const EdgeInsets.only(bottom: 12),
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              decoration: BoxDecoration(
                color: amberColor.withAlpha(25),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: amberColor.withAlpha(70)),
              ),
              child: Row(
                children: [
                  const Icon(Icons.warning_amber_rounded, size: 16, color: amberColor),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      'Could not show output window on current display',
                      style: OutfitStyle.get(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: amberColor,
                      ),
                    ),
                  ),
                ],
              ),
            ),

          // 2. Hint Notice
          Container(
            margin: const EdgeInsets.only(bottom: 14),
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
            decoration: BoxDecoration(
              color: colors.scaffoldBackground.withAlpha(isDark ? 100 : 40),
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: colors.borderSubtle),
            ),
            child: Row(
              children: [
                const Icon(Icons.lightbulb_outline_rounded, size: 15, color: pinkAccent),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    'Click on the screen where you want to display the output window.',
                    style: OutfitStyle.get(
                      fontSize: 12,
                      fontWeight: FontWeight.w500,
                      color: colors.textSecondary,
                    ),
                  ),
                ),
              ],
            ),
          ),

          // 3. Manual Position Toggle Button (Matching FreeShow's pencil bar)
          MouseRegion(
            cursor: SystemMouseCursors.click,
            child: GestureDetector(
              onTap: () => setState(() => _isManualOpen = !_isManualOpen),
              child: Container(
                margin: const EdgeInsets.only(bottom: 14),
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                decoration: BoxDecoration(
                  color: isDark ? const Color(0xFF181824) : colors.surface,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(
                    color: _isManualOpen
                        ? pinkAccent.withAlpha(150)
                        : colors.borderSubtle,
                  ),
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    const Icon(
                      Icons.edit_outlined,
                      size: 14,
                      color: pinkAccent,
                    ),
                    const SizedBox(width: 8),
                    Text(
                      "Can't find the display? Click here to manually change the position.",
                      style: OutfitStyle.get(
                        fontSize: 12,
                        fontWeight: FontWeight.bold,
                        color: isDark ? Colors.white : const Color(0xFF0F172A),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),

          // 4. Expandable Manual Coordinates Configuration
          if (_isManualOpen)
            Container(
              margin: const EdgeInsets.only(bottom: 14),
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: colors.scaffoldBackground.withAlpha(isDark ? 160 : 60),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: colors.borderSubtle),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Manual Display Coordinates (Virtual Screen Space)',
                    style: OutfitStyle.get(
                      fontSize: 11,
                      fontWeight: FontWeight.bold,
                      color: colors.textSecondary,
                    ),
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(
                        child: _buildCoordinateInput('X Offset', _xController, colors),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: _buildCoordinateInput('Y Offset', _yController, colors),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: _buildCoordinateInput('Width', _wController, colors),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: _buildCoordinateInput('Height', _hController, colors),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.end,
                    children: [
                      if (_displayService.hasCustomCoordinates) ...[
                        GlassButton(
                          label: 'Reset to Auto',
                          fontSize: 11,
                          onPressed: () {
                            _displayService.clearCustomCoordinates();
                            setState(() {});
                          },
                        ),
                        const SizedBox(width: 8),
                      ],
                      GlassButton(
                        label: 'Apply Custom Position',
                        isPrimary: true,
                        fontSize: 11,
                        onPressed: _applyManualCoordinates,
                      ),
                    ],
                  ),
                ],
              ),
            ),

          // 5. Visual Monitor Layout Canvas
          Container(
            height: 240,
            decoration: BoxDecoration(
              color: isDark ? const Color(0xFF0F0F16) : const Color(0xFFF1F5F9),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: colors.borderSubtle),
            ),
            child: Stack(
              children: [
                // Layout of displays
                Positioned.fill(
                  child: Padding(
                    padding: const EdgeInsets.all(24.0),
                    child: _buildMonitorLayout(context, displays, selectedDisplay, primary),
                  ),
                ),

                // Bottom Left Rescan Button
                Positioned(
                  left: 12,
                  bottom: 12,
                  child: Tooltip(
                    message: 'Rescan Connected Displays',
                    child: MouseRegion(
                      cursor: SystemMouseCursors.click,
                      child: GestureDetector(
                        onTap: () => _displayService.refreshDisplays(),
                        child: Container(
                          padding: const EdgeInsets.all(8),
                          decoration: BoxDecoration(
                            color: isDark ? const Color(0xFF1E1E2D) : Colors.white,
                            borderRadius: BorderRadius.circular(8),
                            border: Border.all(color: colors.borderSubtle),
                            boxShadow: [
                              BoxShadow(
                                color: Colors.black.withAlpha(20),
                                blurRadius: 4,
                                offset: const Offset(0, 2),
                              ),
                            ],
                          ),
                          child: Icon(
                            Icons.search_rounded,
                            size: 16,
                            color: colors.textSecondary,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
        ],
      ),
      actions: [
        GlassButton(
          label: 'Cancel',
          onPressed: () => Navigator.of(context).pop(),
        ),
        const SizedBox(width: 10),
        GlassButton(
          label: _displayService.isProjectorActive ? 'Update Projection' : 'Project to Screen (F5)',
          isSuccess: true,
          icon: const Icon(Icons.present_to_all_rounded, size: 14, color: Colors.white),
          onPressed: () async {
            Navigator.of(context).pop();
            await _displayService.toggleProjector(context: context);
          },
        ),
      ],
    );
  }

  Widget _buildCoordinateInput(
    String label,
    TextEditingController controller,
    RhemaColors colors,
  ) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: OutfitStyle.get(fontSize: 10, color: colors.textMuted),
        ),
        const SizedBox(height: 4),
        Container(
          height: 32,
          padding: const EdgeInsets.symmetric(horizontal: 8),
          decoration: BoxDecoration(
            color: colors.surface,
            borderRadius: BorderRadius.circular(6),
            border: Border.all(color: colors.borderSubtle),
          ),
          child: TextField(
            controller: controller,
            keyboardType: TextInputType.number,
            style: OutfitStyle.get(fontSize: 12, color: colors.textPrimary),
            decoration: const InputDecoration(
              isDense: true,
              border: InputBorder.none,
              contentPadding: EdgeInsets.symmetric(vertical: 7),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildMonitorLayout(
    BuildContext context,
    List<Display> displays,
    Display? selectedDisplay,
    Display? primary,
  ) {
    final colors = context.colors;
    final isDark = context.isDark;

    if (displays.isEmpty) {
      return Center(
        child: Text(
          'Scanning for displays...',
          style: OutfitStyle.get(fontSize: 13, color: colors.textMuted),
        ),
      );
    }

    return LayoutBuilder(
      builder: (ctx, constraints) {
        // Compute bounding box of all displays in desktop coordinates
        double minX = double.infinity;
        double minY = double.infinity;
        double maxX = -double.infinity;
        double maxY = -double.infinity;

        for (final d in displays) {
          final x = d.visiblePosition?.dx ?? 0.0;
          final y = d.visiblePosition?.dy ?? 0.0;
          final w = d.size.width;
          final h = d.size.height;
          minX = math.min(minX, x);
          minY = math.min(minY, y);
          maxX = math.max(maxX, x + w);
          maxY = math.max(maxY, y + h);
        }

        final totalW = math.max(1.0, maxX - minX);
        final totalH = math.max(1.0, maxY - minY);

        final canvasW = constraints.maxWidth;
        final canvasH = constraints.maxHeight;

        final scale = math.min(canvasW / totalW, canvasH / totalH) * 0.85;
        final offsetX = (canvasW - (totalW * scale)) / 2;
        final offsetY = (canvasH - (totalH * scale)) / 2;

        return Stack(
          children: displays.asMap().entries.map((entry) {
            final idx = entry.key;
            final d = entry.value;
            final isPrimary = primary != null && d.id == primary.id;
            final isSelected = selectedDisplay?.id == d.id;

            final x = ((d.visiblePosition?.dx ?? 0.0) - minX) * scale + offsetX;
            final y = ((d.visiblePosition?.dy ?? 0.0) - minY) * scale + offsetY;
            final w = d.size.width * scale;
            final h = d.size.height * scale;

            const magentaBorder = Color(0xFFEC4899);

            return Positioned(
              left: x,
              top: y,
              width: w,
              height: h,
              child: MouseRegion(
                cursor: SystemMouseCursors.click,
                child: GestureDetector(
                  onTap: () {
                    _displayService.selectDisplay(d);
                    _xController.text = (d.visiblePosition?.dx ?? 0.0).toInt().toString();
                    _yController.text = (d.visiblePosition?.dy ?? 0.0).toInt().toString();
                    _wController.text = d.size.width.toInt().toString();
                    _hController.text = d.size.height.toInt().toString();
                    setState(() {});
                  },
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 160),
                    decoration: BoxDecoration(
                      color: isSelected
                          ? (isDark ? const Color(0xFF231428) : const Color(0xFFFDF2F8))
                          : (isDark ? const Color(0xFF181824) : Colors.white),
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(
                        color: isSelected
                            ? magentaBorder
                            : (isDark ? const Color(0xFF33334D) : const Color(0xFFCBD5E1)),
                        width: isSelected ? 3.0 : 1.5,
                      ),
                      boxShadow: isSelected
                          ? [
                              BoxShadow(
                                color: magentaBorder.withAlpha(80),
                                blurRadius: 12,
                                spreadRadius: 1,
                              ),
                            ]
                          : [],
                    ),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Text(
                          '${idx + 1}',
                          style: OutfitStyle.get(
                            fontSize: (math.max(16.0, (h * 0.35))).clamp(14.0, 32.0).toDouble(),
                            fontWeight: FontWeight.bold,
                            color: isSelected
                                ? (isDark ? Colors.white : const Color(0xFF831843))
                                : colors.textMuted,
                          ),
                        ),
                        if (h > 65) ...[
                          const SizedBox(height: 2),
                          Text(
                            isPrimary ? 'Console' : 'Projector',
                            style: OutfitStyle.get(
                              fontSize: 9,
                              fontWeight: FontWeight.bold,
                              color: isSelected ? magentaBorder : colors.textMuted,
                            ),
                          ),
                          Text(
                            '${d.size.width.toInt()}×${d.size.height.toInt()}',
                            style: OutfitStyle.get(
                              fontSize: 8,
                              color: colors.textMuted,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
              ),
            );
          }).toList(),
        );
      },
    );
  }
}
