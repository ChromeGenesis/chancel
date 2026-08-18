import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import '../models/models.dart';
import '../services/theme_service.dart';
import 'glass_widgets.dart';

/// Modal dialog for creating and editing countdown presets and custom timers.
class CountdownEditorModal extends StatefulWidget {
  final CountdownItem initialItem;
  final bool isNew;
  final ValueChanged<CountdownItem> onSaveAndBroadcast;

  const CountdownEditorModal({
    super.key,
    required this.initialItem,
    required this.isNew,
    required this.onSaveAndBroadcast,
  });

  static Future<void> show(
    BuildContext context, {
    CountdownItem? initial,
    required ValueChanged<CountdownItem> onSaveAndBroadcast,
  }) {
    final isNew = initial == null;
    final item =
        initial ??
        CountdownItem(
          id: 'custom_${DateTime.now().millisecondsSinceEpoch}',
          title: 'Sunday Service',
          subtitle: 'Service Starts In',
          totalSeconds: 300,
          style: 'glow',
        );

    return showDialog(
      context: context,
      barrierColor: Colors.black.withAlpha(180),
      builder: (ctx) => CountdownEditorModal(
        initialItem: item,
        isNew: isNew,
        onSaveAndBroadcast: onSaveAndBroadcast,
      ),
    );
  }

  @override
  State<CountdownEditorModal> createState() => _CountdownEditorModalState();
}

class _CountdownEditorModalState extends State<CountdownEditorModal> {
  late final TextEditingController _titleController;
  late final TextEditingController _subtitleController;
  late final TextEditingController _endMsgController;
  late int _minutes;
  late int _seconds;
  late String _selectedStyle;
  late bool _countUp;

  @override
  void initState() {
    super.initState();
    _titleController = TextEditingController(text: widget.initialItem.title);
    _subtitleController = TextEditingController(
      text: widget.initialItem.subtitle,
    );
    _endMsgController = TextEditingController(
      text: widget.initialItem.endMessage,
    );
    _minutes = widget.initialItem.totalSeconds ~/ 60;
    _seconds = widget.initialItem.totalSeconds % 60;
    _selectedStyle = widget.initialItem.style;
    _countUp = widget.initialItem.countUpWhenFinished;
  }

  @override
  void dispose() {
    _titleController.dispose();
    _subtitleController.dispose();
    _endMsgController.dispose();
    super.dispose();
  }

  Widget _buildStyleCard({
    required String id,
    required String title,
    required String description,
    required IconData icon,
  }) {
    final isSelected = id == _selectedStyle;
    final colors = context.colors;
    final isDark = context.isDark;

    return MouseRegion(
      cursor: SystemMouseCursors.click,
      child: GestureDetector(
        onTap: () => setState(() => _selectedStyle = id),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 140),
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
          decoration: BoxDecoration(
            color: isSelected
                ? colors.primary.withAlpha(isDark ? 45 : 35)
                : colors.surface.withAlpha(isDark ? 110 : 160),
            borderRadius: BorderRadius.circular(10),
            border: Border.all(
              color: isSelected
                  ? colors.primary
                  : colors.border.withAlpha(isDark ? 30 : 20),
              width: isSelected ? 1.4 : 1.0,
            ),
            boxShadow: isSelected
                ? [
                    BoxShadow(
                      color: colors.goldGlow,
                      blurRadius: 10,
                      offset: const Offset(0, 2),
                    ),
                  ]
                : null,
          ),
          child: Row(
            children: [
              Container(
                width: 28,
                height: 28,
                decoration: BoxDecoration(
                  color: isSelected
                      ? colors.primary.withAlpha(50)
                      : Colors.white.withAlpha(15),
                  shape: BoxShape.circle,
                  border: Border.all(
                    color: isSelected
                        ? colors.primary.withAlpha(140)
                        : Colors.white.withAlpha(30),
                    width: 0.8,
                  ),
                ),
                child: Icon(
                  icon,
                  size: 15,
                  color: isSelected
                      ? colors.primary
                      : (isDark ? Colors.white70 : Colors.black87),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      title,
                      style: GoogleFonts.outfit(
                        fontSize: 11.5,
                        fontWeight: isSelected
                            ? FontWeight.bold
                            : FontWeight.w600,
                        color: isSelected ? colors.primary : colors.textPrimary,
                      ),
                    ),
                    Text(
                      description,
                      style: GoogleFonts.outfit(
                        fontSize: 9.5,
                        color: colors.textSecondary,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ),
              ),
              if (isSelected) ...[
                const SizedBox(width: 4),
                Icon(
                  Icons.check_circle_rounded,
                  size: 14,
                  color: colors.primary,
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  void _submit() {
    final totalSec = (_minutes * 60) + _seconds;
    if (totalSec <= 0) return;
    final updated = widget.initialItem.copyWith(
      title: _titleController.text.trim(),
      subtitle: _subtitleController.text.trim(),
      totalSeconds: totalSec,
      remainingSeconds: totalSec,
      style: _selectedStyle,
      endMessage: _endMsgController.text.trim(),
      countUpWhenFinished: _countUp,
    );
    Navigator.of(context).pop();
    widget.onSaveAndBroadcast(updated);
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final isDark = context.isDark;

    return Center(
      child: Material(
        color: Colors.transparent,
        child: Container(
          width: 520,
          padding: const EdgeInsets.all(22),
          decoration: BoxDecoration(
            color: colors.surface.withAlpha(245),
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: colors.borderGlass, width: 1.0),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withAlpha(120),
                blurRadius: 28,
                offset: const Offset(0, 10),
              ),
            ],
          ),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Header
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Row(
                      children: [
                        Container(
                          width: 34,
                          height: 34,
                          decoration: BoxDecoration(
                            color: colors.goldPrimary.withAlpha(40),
                            borderRadius: BorderRadius.circular(9),
                            border: Border.all(
                              color: colors.goldPrimary.withAlpha(90),
                            ),
                          ),
                          child: Icon(
                            Icons.timer_outlined,
                            color: colors.goldPrimary,
                            size: 18,
                          ),
                        ),
                        const SizedBox(width: 10),
                        Text(
                          widget.isNew ? 'Create Countdown' : 'Edit Countdown',
                          style: GoogleFonts.outfit(
                            fontSize: 16,
                            fontWeight: FontWeight.bold,
                            color: colors.textPrimary,
                          ),
                        ),
                      ],
                    ),
                    GlassIconButton(
                      icon: Icons.close,
                      size: 28,
                      iconSize: 15,
                      onPressed: () => Navigator.of(context).pop(),
                    ),
                  ],
                ),
                const SizedBox(height: 16),

                // Title
                Text(
                  'Countdown Title',
                  style: GoogleFonts.outfit(
                    fontSize: 11,
                    fontWeight: FontWeight.bold,
                    color: colors.textSecondary,
                  ),
                ),
                const SizedBox(height: 5),
                TextField(
                  controller: _titleController,
                  style: GoogleFonts.outfit(
                    fontSize: 13,
                    color: isDark ? Colors.white : Colors.black87,
                  ),
                  decoration: glassInputDecoration(
                    context: context,
                    hintText: 'e.g. Pre-Service Welcome',
                  ),
                ),
                const SizedBox(height: 12),

                // Subtitle
                Text(
                  'Subtitle / Caption',
                  style: GoogleFonts.outfit(
                    fontSize: 11,
                    fontWeight: FontWeight.bold,
                    color: colors.textSecondary,
                  ),
                ),
                const SizedBox(height: 5),
                TextField(
                  controller: _subtitleController,
                  style: GoogleFonts.outfit(
                    fontSize: 13,
                    color: isDark ? Colors.white : Colors.black87,
                  ),
                  decoration: glassInputDecoration(
                    context: context,
                    hintText: 'e.g. Service Begins In',
                  ),
                ),
                const SizedBox(height: 14),

                // Duration Stepper (Minutes & Seconds)
                Text(
                  'Duration (Minutes : Seconds)',
                  style: GoogleFonts.outfit(
                    fontSize: 11,
                    fontWeight: FontWeight.bold,
                    color: colors.textSecondary,
                  ),
                ),
                const SizedBox(height: 6),
                Row(
                  children: [
                    // Minutes picker
                    Expanded(
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 8,
                        ),
                        decoration: BoxDecoration(
                          color: colors.surface.withAlpha(isDark ? 140 : 180),
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(
                            color: colors.border.withAlpha(isDark ? 30 : 20),
                          ),
                        ),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text(
                              'Minutes',
                              style: GoogleFonts.outfit(
                                fontSize: 12,
                                color: colors.textSecondary,
                              ),
                            ),
                            Row(
                              children: [
                                IconButton(
                                  icon: const Icon(Icons.remove, size: 16),
                                  visualDensity: VisualDensity.compact,
                                  onPressed: () {
                                    if (_minutes > 0) {
                                      setState(() => _minutes--);
                                    }
                                  },
                                ),
                                Text(
                                  _minutes.toString().padLeft(2, '0'),
                                  style: GoogleFonts.outfit(
                                    fontSize: 15,
                                    fontWeight: FontWeight.bold,
                                    color: colors.primary,
                                  ),
                                ),
                                IconButton(
                                  icon: const Icon(Icons.add, size: 16),
                                  visualDensity: VisualDensity.compact,
                                  onPressed: () => setState(() => _minutes++),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    // Seconds picker
                    Expanded(
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 8,
                        ),
                        decoration: BoxDecoration(
                          color: colors.surface.withAlpha(isDark ? 140 : 180),
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(
                            color: colors.border.withAlpha(isDark ? 30 : 20),
                          ),
                        ),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text(
                              'Seconds',
                              style: GoogleFonts.outfit(
                                fontSize: 12,
                                color: colors.textSecondary,
                              ),
                            ),
                            Row(
                              children: [
                                IconButton(
                                  icon: const Icon(Icons.remove, size: 16),
                                  visualDensity: VisualDensity.compact,
                                  onPressed: () {
                                    if (_seconds >= 5) {
                                      setState(() => _seconds -= 5);
                                    } else {
                                      setState(() => _seconds = 0);
                                    }
                                  },
                                ),
                                Text(
                                  _seconds.toString().padLeft(2, '0'),
                                  style: GoogleFonts.outfit(
                                    fontSize: 15,
                                    fontWeight: FontWeight.bold,
                                    color: colors.primary,
                                  ),
                                ),
                                IconButton(
                                  icon: const Icon(Icons.add, size: 16),
                                  visualDensity: VisualDensity.compact,
                                  onPressed: () {
                                    if (_seconds <= 50) {
                                      setState(() => _seconds += 5);
                                    } else {
                                      setState(() => _seconds = 59);
                                    }
                                  },
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 14),

                // Visual Style Selector
                Text(
                  'Display Progress Style',
                  style: GoogleFonts.outfit(
                    fontSize: 11,
                    fontWeight: FontWeight.bold,
                    color: colors.textSecondary,
                  ),
                ),
                const SizedBox(height: 6),
                GridView.count(
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  crossAxisCount: 2,
                  crossAxisSpacing: 8,
                  mainAxisSpacing: 8,
                  childAspectRatio: 2.8,
                  children: [
                    _buildStyleCard(
                      id: 'ring',
                      title: 'Circular Ring',
                      description: 'Circular gauge (Debates & Timers)',
                      icon: Icons.timelapse_outlined,
                    ),
                    _buildStyleCard(
                      id: 'glow',
                      title: 'Linear Glow',
                      description: 'Horizontal neon bar (Broadcast)',
                      icon: Icons.linear_scale,
                    ),
                    _buildStyleCard(
                      id: 'sanctuary',
                      title: 'Linear Royal',
                      description: 'Serif gradient bar (Church)',
                      icon: Icons.church_outlined,
                    ),
                    _buildStyleCard(
                      id: 'minimal',
                      title: 'Minimal Clean',
                      description: 'Text-only timer display',
                      icon: Icons.hourglass_empty_outlined,
                    ),
                  ],
                ),
                const SizedBox(height: 14),

                // End Message
                Text(
                  'Completion Message',
                  style: GoogleFonts.outfit(
                    fontSize: 11,
                    fontWeight: FontWeight.bold,
                    color: colors.textSecondary,
                  ),
                ),
                const SizedBox(height: 5),
                TextField(
                  controller: _endMsgController,
                  style: GoogleFonts.outfit(
                    fontSize: 13,
                    color: isDark ? Colors.white : Colors.black87,
                  ),
                  decoration: glassInputDecoration(
                    context: context,
                    hintText: 'e.g. Welcome to Sanctuary',
                  ),
                ),
                const SizedBox(height: 12),

                // Overtime toggle
                Row(
                  children: [
                    Checkbox(
                      value: _countUp,
                      activeColor: colors.primary,
                      onChanged: (v) => setState(() => _countUp = v ?? true),
                    ),
                    Text(
                      'Count up in red (+00:01) if timer runs over',
                      style: GoogleFonts.outfit(
                        fontSize: 11.5,
                        color: isDark ? Colors.white70 : Colors.black87,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 16),

                // Buttons
                Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    GlassButton(
                      label: 'Cancel',
                      onPressed: () => Navigator.of(context).pop(),
                    ),
                    const SizedBox(width: 8),
                    GlassButton(
                      label: 'Broadcast Live',
                      isPrimary: true,
                      icon: const Icon(Icons.play_arrow, size: 15),
                      onPressed: _submit,
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
