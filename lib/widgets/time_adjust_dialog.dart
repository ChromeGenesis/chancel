import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';

import '../services/theme_service.dart';
import 'glass/glass_button.dart';
import 'glass/glass_input.dart';
import 'shared/glass_modal_shell.dart';

/// Modal dialog that allows operators to increment or decrement the live countdown
/// by any custom amount of minutes and seconds.
class TimeAdjustDialog extends StatefulWidget {
  final ValueChanged<int> onAdjust;

  const TimeAdjustDialog({
    super.key,
    required this.onAdjust,
  });

  static Future<void> show(
    BuildContext context, {
    required ValueChanged<int> onAdjust,
  }) {
    return showDialog(
      context: context,
      barrierColor: Colors.black.withAlpha(180),
      builder: (ctx) => TimeAdjustDialog(onAdjust: onAdjust),
    );
  }

  @override
  State<TimeAdjustDialog> createState() => _TimeAdjustDialogState();
}

class _TimeAdjustDialogState extends State<TimeAdjustDialog> {
  late final TextEditingController _minCtrl;
  late final TextEditingController _secCtrl;
  bool _isAdd = true; // true = Add (+), false = Subtract (-)

  @override
  void initState() {
    super.initState();
    _minCtrl = TextEditingController(text: '1');
    _secCtrl = TextEditingController(text: '00');
  }

  @override
  void dispose() {
    _minCtrl.dispose();
    _secCtrl.dispose();
    super.dispose();
  }

  void _apply(int multiplier) {
    final mins = int.tryParse(_minCtrl.text.trim()) ?? 0;
    final secs = int.tryParse(_secCtrl.text.trim()) ?? 0;
    final totalSec = (mins * 60 + secs) * multiplier;

    if (totalSec != 0) {
      widget.onAdjust(totalSec);
    }
    Navigator.of(context).pop();
  }

  void _applyPreset(int seconds) {
    widget.onAdjust(seconds);
    Navigator.of(context).pop();
  }

  Widget _buildQuickChip(
    BuildContext context,
    String label,
    int seconds,
    Color color,
  ) {
    final isNegative = seconds < 0;
    return InkWell(
      onTap: () => _applyPreset(seconds),
      borderRadius: BorderRadius.circular(8),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        decoration: BoxDecoration(
          color: color.withAlpha(20),
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: color.withAlpha(50)),
        ),
        child: Text(
          label,
          style: GoogleFonts.firaCode(
            fontSize: 12,
            fontWeight: FontWeight.w600,
            color: isNegative ? context.colors.roseDanger : color,
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final isDark = context.isDark;

    return GlassModalShell(
      width: 440,
      icon: Icon(Icons.more_time_rounded, color: colors.goldPrimary, size: 18),
      title: 'Adjust Countdown Time',
      subtitle: 'Add or subtract any number of minutes & seconds',
      actions: [
        GlassButton(
          label: 'Cancel',
          onPressed: () => Navigator.of(context).pop(),
        ),
        const SizedBox(width: 8),
        GlassButton(
          label: _isAdd ? 'Add Time (+)' : 'Subtract Time (-)',
          isPrimary: _isAdd,
          isDanger: !_isAdd,
          icon: Icon(_isAdd ? Icons.add : Icons.remove, size: 15),
          onPressed: () => _apply(_isAdd ? 1 : -1),
        ),
      ],
      body: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Mode toggle: Add or Subtract
          Row(
            children: [
              Expanded(
                child: InkWell(
                  onTap: () => setState(() => _isAdd = true),
                  borderRadius: BorderRadius.circular(8),
                  child: Container(
                    padding: const EdgeInsets.symmetric(vertical: 8),
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: _isAdd
                          ? colors.goldPrimary.withAlpha(isDark ? 40 : 50)
                          : colors.surface.withAlpha(isDark ? 100 : 150),
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(
                        color: _isAdd
                            ? colors.goldPrimary
                            : colors.border.withAlpha(30),
                        width: _isAdd ? 1.5 : 1,
                      ),
                    ),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(
                          Icons.add_circle_outline,
                          size: 15,
                          color: _isAdd
                              ? colors.goldPrimary
                              : colors.textSecondary,
                        ),
                        const SizedBox(width: 6),
                        Text(
                          'Add Time (+)',
                          style: GoogleFonts.outfit(
                            fontSize: 12,
                            fontWeight: FontWeight.bold,
                            color: _isAdd
                                ? colors.goldPrimary
                                : colors.textSecondary,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: InkWell(
                  onTap: () => setState(() => _isAdd = false),
                  borderRadius: BorderRadius.circular(8),
                  child: Container(
                    padding: const EdgeInsets.symmetric(vertical: 8),
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: !_isAdd
                          ? colors.roseDanger.withAlpha(isDark ? 40 : 50)
                          : colors.surface.withAlpha(isDark ? 100 : 150),
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(
                        color: !_isAdd
                            ? colors.roseDanger
                            : colors.border.withAlpha(30),
                        width: !_isAdd ? 1.5 : 1,
                      ),
                    ),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(
                          Icons.remove_circle_outline,
                          size: 15,
                          color: !_isAdd
                              ? colors.roseDanger
                              : colors.textSecondary,
                        ),
                        const SizedBox(width: 6),
                        Text(
                          'Subtract Time (-)',
                          style: GoogleFonts.outfit(
                            fontSize: 12,
                            fontWeight: FontWeight.bold,
                            color: !_isAdd
                                ? colors.roseDanger
                                : colors.textSecondary,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 18),

          // Custom Input: Minutes & Seconds
          Row(
            children: [
              // Minutes
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Minutes',
                      style: GoogleFonts.outfit(
                        fontSize: 11,
                        fontWeight: FontWeight.bold,
                        color: colors.textSecondary,
                      ),
                    ),
                    const SizedBox(height: 5),
                    TextField(
                      controller: _minCtrl,
                      keyboardType: TextInputType.number,
                      inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                      textAlign: TextAlign.center,
                      style: GoogleFonts.firaCode(
                        fontSize: 18,
                        fontWeight: FontWeight.bold,
                        color: colors.textPrimary,
                      ),
                      decoration: glassInputDecoration(
                        context: context,
                        hintText: '0',
                      ),
                    ),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.only(top: 20, left: 8, right: 8),
                child: Text(
                  ':',
                  style: GoogleFonts.firaCode(
                    fontSize: 22,
                    fontWeight: FontWeight.bold,
                    color: colors.textSecondary,
                  ),
                ),
              ),
              // Seconds
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Seconds',
                      style: GoogleFonts.outfit(
                        fontSize: 11,
                        fontWeight: FontWeight.bold,
                        color: colors.textSecondary,
                      ),
                    ),
                    const SizedBox(height: 5),
                    TextField(
                      controller: _secCtrl,
                      keyboardType: TextInputType.number,
                      inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                      textAlign: TextAlign.center,
                      style: GoogleFonts.firaCode(
                        fontSize: 18,
                        fontWeight: FontWeight.bold,
                        color: colors.textPrimary,
                      ),
                      decoration: glassInputDecoration(
                        context: context,
                        hintText: '00',
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 18),

          // Quick Presets
          Text(
            'Quick Presets',
            style: GoogleFonts.outfit(
              fontSize: 11,
              fontWeight: FontWeight.bold,
              color: colors.textSecondary,
            ),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              _buildQuickChip(context, '-5m', -300, colors.textSecondary),
              _buildQuickChip(context, '-1m', -60, colors.textSecondary),
              _buildQuickChip(context, '-30s', -30, colors.textSecondary),
              _buildQuickChip(context, '+30s', 30, colors.goldPrimary),
              _buildQuickChip(context, '+1m', 60, colors.goldPrimary),
              _buildQuickChip(context, '+2m', 120, colors.goldPrimary),
              _buildQuickChip(context, '+5m', 300, colors.goldPrimary),
              _buildQuickChip(context, '+10m', 600, colors.goldPrimary),
            ],
          ),
        ],
      ),
    );
  }
}
