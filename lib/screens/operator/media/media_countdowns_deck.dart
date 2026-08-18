import 'dart:async';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../../models/models.dart';
import '../../../services/display_sync.dart';
import '../../../services/theme_service.dart';
import '../../../widgets/glass_widgets.dart';

class MediaCountdownsDeck extends StatefulWidget {
  const MediaCountdownsDeck({super.key});

  @override
  State<MediaCountdownsDeck> createState() => _MediaCountdownsDeckState();
}

class _MediaCountdownsDeckState extends State<MediaCountdownsDeck> {
  final DisplaySyncService _displaySync = DisplaySyncService.instance;
  Timer? _liveTicker;

  final List<CountdownItem> _presets = [
    CountdownItem(
      id: 'pre_service_5m',
      title: 'MCFAN Sunday Worship',
      subtitle: 'Service Begins In',
      totalSeconds: 300,
      style: 'glow',
      endMessage: 'Welcome to MCFAN Outreach!',
    ),
    CountdownItem(
      id: 'debate_session_3m',
      title: 'MCFAN Debate / Speech',
      subtitle: 'Timed Presentation / Debate',
      totalSeconds: 180,
      style: 'ring',
      endMessage: "Time's Up! Next Speaker",
      countUpWhenFinished: true,
    ),
    CountdownItem(
      id: 'fellowship_10m',
      title: 'MCFAN Welcome & Fellowship',
      subtitle: 'Gathering In',
      totalSeconds: 600,
      style: 'ring',
      endMessage: 'Welcome to Grace Family',
    ),
    CountdownItem(
      id: 'prelude_15m',
      title: 'MCFAN Sanctuary Prelude',
      subtitle: 'Sunday Service Starting In',
      totalSeconds: 900,
      style: 'ring',
      endMessage: 'Let Us Worship',
    ),
    CountdownItem(
      id: 'prayer_3m',
      title: 'Silent Prayer & Reflection',
      subtitle: 'Preparing Our Hearts',
      totalSeconds: 180,
      style: 'sanctuary',
      endMessage: 'Amen',
    ),
    CountdownItem(
      id: 'intercession_7m',
      title: 'Corporate Intercession',
      subtitle: 'Praying Together',
      totalSeconds: 420,
      style: 'sanctuary',
      endMessage: 'Amen',
    ),
    CountdownItem(
      id: 'sermon_30m',
      title: 'The Living Word',
      subtitle: 'Sermon Message Timer',
      totalSeconds: 1800,
      style: 'glow',
      endMessage: 'Glory to God',
    ),
    CountdownItem(
      id: 'giving_1m',
      title: 'Tithes & Offerings',
      subtitle: 'Giving With Joy',
      totalSeconds: 60,
      style: 'minimal',
      endMessage: 'God Bless You',
    ),
  ];

  @override
  void initState() {
    super.initState();
    _displaySync.addListener(_onSyncChange);
    _checkLiveTicker();
  }

  void _onSyncChange() {
    if (mounted) {
      _checkLiveTicker();
      setState(() {});
    }
  }

  void _checkLiveTicker() {
    final active = _displaySync.state.activeCountdown;
    if (active != null && active.isRunning && _displaySync.state.isLive) {
      _liveTicker ??= Timer.periodic(const Duration(milliseconds: 250), (_) {
        if (mounted) setState(() {});
      });
    } else {
      _liveTicker?.cancel();
      _liveTicker = null;
    }
  }

  @override
  void dispose() {
    _displaySync.removeListener(_onSyncChange);
    _liveTicker?.cancel();
    super.dispose();
  }

  void _broadcastCountdown(CountdownItem item, {bool autoStart = true}) {
    final remaining = item.totalSeconds;
    final targetEpoch = autoStart
        ? DateTime.now().millisecondsSinceEpoch + (remaining * 1000)
        : 0;

    final readyItem = item.copyWith(
      remainingSeconds: remaining,
      isRunning: autoStart,
      targetEpochMs: targetEpoch,
    );

    _displaySync.setLiveCountdown(readyItem);
    GlassSnackbar.show(
      context,
      type: SnackType.success,
      title: 'Countdown Broadcast',
      message: 'Broadcasting "${item.title}" live (${item.totalSeconds ~/ 60}m).',
    );
  }

  Future<void> _openCountdownEditor({CountdownItem? initial}) async {
    final isNew = initial == null;
    final item = initial ??
        CountdownItem(
          id: 'custom_${DateTime.now().millisecondsSinceEpoch}',
          title: 'Sunday Service',
          subtitle: 'Service Starts In',
          totalSeconds: 300,
          style: 'glow',
        );

    final titleController = TextEditingController(text: item.title);
    final subtitleController = TextEditingController(text: item.subtitle);
    final endMsgController = TextEditingController(text: item.endMessage);
    int minutes = item.totalSeconds ~/ 60;
    int seconds = item.totalSeconds % 60;
    String selectedStyle = item.style;
    bool countUp = item.countUpWhenFinished;

    await showDialog(
      context: context,
      barrierColor: Colors.black.withAlpha(180),
      builder: (ctx) {
        return StatefulBuilder(
          builder: (dialogCtx, setDialogState) {
            final colors = dialogCtx.colors;
            final isDark = dialogCtx.isDark;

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
                                  isNew ? 'Create Countdown' : 'Edit Countdown',
                                  style: GoogleFonts.outfit(
                                    fontSize: 16,
                                    fontWeight: FontWeight.bold,
                                    color: isDark ? Colors.white : const Color(0xFF0F172A),
                                  ),
                                ),
                              ],
                            ),
                            GlassIconButton(
                              icon: Icons.close,
                              size: 28,
                              iconSize: 15,
                              onPressed: () => Navigator.of(dialogCtx).pop(),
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
                          controller: titleController,
                          style: GoogleFonts.outfit(fontSize: 13, color: isDark ? Colors.white : Colors.black87),
                          decoration: glassInputDecoration(
                            context: dialogCtx,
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
                          controller: subtitleController,
                          style: GoogleFonts.outfit(fontSize: 13, color: isDark ? Colors.white : Colors.black87),
                          decoration: glassInputDecoration(
                            context: dialogCtx,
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
                                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                                decoration: BoxDecoration(
                                  color: colors.surface.withAlpha(isDark ? 140 : 180),
                                  borderRadius: BorderRadius.circular(10),
                                  border: Border.all(color: colors.border.withAlpha(isDark ? 30 : 20)),
                                ),
                                child: Row(
                                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                  children: [
                                    Text('Minutes', style: GoogleFonts.outfit(fontSize: 12, color: colors.textSecondary)),
                                    Row(
                                      children: [
                                        IconButton(
                                          icon: const Icon(Icons.remove, size: 16),
                                          visualDensity: VisualDensity.compact,
                                          onPressed: () {
                                            if (minutes > 0) setDialogState(() => minutes--);
                                          },
                                        ),
                                        Text(
                                          minutes.toString().padLeft(2, '0'),
                                          style: GoogleFonts.outfit(fontSize: 15, fontWeight: FontWeight.bold, color: colors.primary),
                                        ),
                                        IconButton(
                                          icon: const Icon(Icons.add, size: 16),
                                          visualDensity: VisualDensity.compact,
                                          onPressed: () => setDialogState(() => minutes++),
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
                                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                                decoration: BoxDecoration(
                                  color: colors.surface.withAlpha(isDark ? 140 : 180),
                                  borderRadius: BorderRadius.circular(10),
                                  border: Border.all(color: colors.border.withAlpha(isDark ? 30 : 20)),
                                ),
                                child: Row(
                                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                  children: [
                                    Text('Seconds', style: GoogleFonts.outfit(fontSize: 12, color: colors.textSecondary)),
                                    Row(
                                      children: [
                                        IconButton(
                                          icon: const Icon(Icons.remove, size: 16),
                                          visualDensity: VisualDensity.compact,
                                          onPressed: () {
                                            if (seconds >= 5) {
                                              setDialogState(() => seconds -= 5);
                                            } else {
                                              setDialogState(() => seconds = 0);
                                            }
                                          },
                                        ),
                                        Text(
                                          seconds.toString().padLeft(2, '0'),
                                          style: GoogleFonts.outfit(fontSize: 15, fontWeight: FontWeight.bold, color: colors.primary),
                                        ),
                                        IconButton(
                                          icon: const Icon(Icons.add, size: 16),
                                          visualDensity: VisualDensity.compact,
                                          onPressed: () {
                                            if (seconds <= 50) {
                                              setDialogState(() => seconds += 5);
                                            } else {
                                              setDialogState(() => seconds = 59);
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
                        Wrap(
                          spacing: 6,
                          runSpacing: 6,
                          children: [
                            _buildStyleChip('ring', '⭕ Circular Ring (Debate / Timer)', selectedStyle, (v) => setDialogState(() => selectedStyle = v)),
                            _buildStyleChip('glow', '━ Linear Glow (Broadcast)', selectedStyle, (v) => setDialogState(() => selectedStyle = v)),
                            _buildStyleChip('sanctuary', '━ Linear Royal (Church)', selectedStyle, (v) => setDialogState(() => selectedStyle = v)),
                            _buildStyleChip('minimal', '━ Minimal Clean', selectedStyle, (v) => setDialogState(() => selectedStyle = v)),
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
                          controller: endMsgController,
                          style: GoogleFonts.outfit(fontSize: 13, color: isDark ? Colors.white : Colors.black87),
                          decoration: glassInputDecoration(
                            context: dialogCtx,
                            hintText: 'e.g. Welcome to Sanctuary',
                          ),
                        ),
                        const SizedBox(height: 12),

                        // Overtime toggle
                        Row(
                          children: [
                            Checkbox(
                              value: countUp,
                              activeColor: colors.primary,
                              onChanged: (v) => setDialogState(() => countUp = v ?? true),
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
                              onPressed: () => Navigator.of(dialogCtx).pop(),
                            ),
                            const SizedBox(width: 8),
                            GlassButton(
                              label: 'Broadcast Live',
                              isPrimary: true,
                              icon: const Icon(Icons.play_arrow, size: 15),
                              onPressed: () {
                                final totalSec = (minutes * 60) + seconds;
                                if (totalSec <= 0) return;
                                final updated = item.copyWith(
                                  title: titleController.text.trim(),
                                  subtitle: subtitleController.text.trim(),
                                  totalSeconds: totalSec,
                                  remainingSeconds: totalSec,
                                  style: selectedStyle,
                                  endMessage: endMsgController.text.trim(),
                                  countUpWhenFinished: countUp,
                                );
                                Navigator.of(dialogCtx).pop();
                                _broadcastCountdown(updated, autoStart: true);
                              },
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            );
          },
        );
      },
    );
  }

  Widget _buildStyleChip(String id, String label, String current, ValueChanged<String> onSelect) {
    final isSelected = id == current;
    return GlassChip(
      label: label,
      isSelected: isSelected,
      onTap: () => onSelect(id),
    );
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final isDark = context.isDark;
    final state = _displaySync.state;
    final activeCd = state.activeCountdown;
    final isCdLive = state.isLive && !state.isClear && state.contentType == ContentType.countdown && activeCd != null;

    final remainingSec = activeCd?.calculateRemainingSeconds() ?? 0;
    final isRunning = activeCd?.isRunning ?? false;

    return SingleChildScrollView(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // ── Live Countdown Status & Master Transport Strip ─────────────────────
          if (isCdLive) ...[
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  colors: [
                    colors.primary.withAlpha(isDark ? 35 : 45),
                    colors.surface.withAlpha(isDark ? 160 : 200),
                  ],
                ),
                borderRadius: BorderRadius.circular(14),
                border: Border.all(
                  color: colors.primary.withAlpha(120),
                  width: 1.2,
                ),
                boxShadow: [
                  BoxShadow(
                    color: colors.goldGlow,
                    blurRadius: 16,
                    offset: const Offset(0, 4),
                  ),
                ],
              ),
              child: Column(
                children: [
                  Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                        decoration: BoxDecoration(
                          color: isRunning ? const Color(0xFF22C55E) : Colors.amber,
                          borderRadius: BorderRadius.circular(5),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              isRunning ? Icons.fiber_manual_record : Icons.pause,
                              size: 10,
                              color: Colors.black,
                            ),
                            const SizedBox(width: 4),
                            Text(
                              isRunning ? 'LIVE ON AIR' : 'PAUSED',
                              style: GoogleFonts.outfit(
                                fontSize: 10,
                                fontWeight: FontWeight.w900,
                                color: Colors.black,
                                letterSpacing: 0.5,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              activeCd.title,
                              style: GoogleFonts.outfit(
                                fontSize: 13,
                                fontWeight: FontWeight.bold,
                                color: isDark ? Colors.white : const Color(0xFF0F172A),
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                            Text(
                              activeCd.subtitle,
                              style: GoogleFonts.outfit(
                                fontSize: 10.5,
                                color: colors.textSecondary,
                              ),
                            ),
                          ],
                        ),
                      ),
                      // Time Digits
                      Text(
                        formatDurationMs(remainingSec.abs() * 1000),
                        style: GoogleFonts.outfit(
                          fontSize: 26,
                          fontWeight: FontWeight.w900,
                          color: remainingSec < 0 ? const Color(0xFFFF5252) : colors.primary,
                          letterSpacing: 1.5,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  // Transport Control Buttons
                  Row(
                    children: [
                      // Play/Pause button
                      ElevatedButton.icon(
                        icon: Icon(isRunning ? Icons.pause : Icons.play_arrow, size: 16),
                        label: Text(isRunning ? 'Pause' : 'Start'),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: isRunning ? Colors.amber : colors.primary,
                          foregroundColor: Colors.black,
                          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                        ),
                        onPressed: _displaySync.toggleCountdownPlay,
                      ),
                      const SizedBox(width: 8),
                      // Reset button
                      OutlinedButton.icon(
                        icon: const Icon(Icons.restart_alt, size: 15),
                        label: const Text('Reset'),
                        style: OutlinedButton.styleFrom(
                          foregroundColor: isDark ? Colors.white70 : Colors.black87,
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                        ),
                        onPressed: _displaySync.resetCountdown,
                      ),
                      const SizedBox(width: 8),
                      // -1m / +1m / +5m
                      _buildQuickAdjustButton('-1m', () => _displaySync.adjustCountdownSeconds(-60)),
                      const SizedBox(width: 4),
                      _buildQuickAdjustButton('+1m', () => _displaySync.adjustCountdownSeconds(60)),
                      const SizedBox(width: 4),
                      _buildQuickAdjustButton('+5m', () => _displaySync.adjustCountdownSeconds(300)),
                      const Spacer(),
                      // End / Show Logo
                      OutlinedButton.icon(
                        icon: const Icon(Icons.stop_circle_outlined, size: 15, color: Colors.redAccent),
                        label: const Text('End Countdown', style: TextStyle(color: Colors.redAccent)),
                        style: OutlinedButton.styleFrom(
                          side: BorderSide(color: Colors.redAccent.withAlpha(120)),
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                        ),
                        onPressed: _displaySync.showLogo,
                      ),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),
          ],

          // ── Preset Library Section ──────────────────────────────────────────
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                'SERVICE COUNTDOWN PRESETS',
                style: GoogleFonts.outfit(
                  fontSize: 11,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 1.0,
                  color: colors.textSecondary,
                ),
              ),
              GlassButton(
                icon: const Icon(Icons.add, size: 13),
                label: 'Custom Countdown',
                onPressed: () => _openCountdownEditor(),
              ),
            ],
          ),
          const SizedBox(height: 10),

          // Presets Grid
          GridView.builder(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: 3,
              crossAxisSpacing: 10,
              mainAxisSpacing: 10,
              childAspectRatio: 1.45,
            ),
            itemCount: _presets.length,
            itemBuilder: (context, index) {
              final preset = _presets[index];
              final isCurrent = isCdLive && activeCd.id == preset.id;

              return _buildCountdownCard(preset, isCurrent);
            },
          ),
        ],
      ),
    );
  }

  Widget _buildQuickAdjustButton(String label, VoidCallback onTap) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(6),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 5),
        decoration: BoxDecoration(
          color: Colors.white.withAlpha(20),
          borderRadius: BorderRadius.circular(6),
          border: Border.all(color: Colors.white.withAlpha(30)),
        ),
        child: Text(
          label,
          style: GoogleFonts.outfit(fontSize: 11, fontWeight: FontWeight.bold),
        ),
      ),
    );
  }

  Widget _buildCountdownCard(CountdownItem preset, bool isCurrent) {
    final colors = context.colors;
    final isDark = context.isDark;
    final durationStr = '${preset.totalSeconds ~/ 60}:${(preset.totalSeconds % 60).toString().padLeft(2, '0')}';

    return MouseRegion(
      cursor: SystemMouseCursors.click,
      child: GestureDetector(
        onTap: () => _broadcastCountdown(preset, autoStart: true),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: isCurrent
                ? colors.primary.withAlpha(isDark ? 40 : 50)
                : colors.surface.withAlpha(isDark ? 120 : 160),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: isCurrent
                  ? colors.primary
                  : colors.border.withAlpha(isDark ? 30 : 20),
              width: isCurrent ? 1.5 : 1.0,
            ),
            boxShadow: isCurrent
                ? [
                    BoxShadow(
                      color: colors.goldGlow,
                      blurRadius: 12,
                      offset: const Offset(0, 3),
                    ),
                  ]
                : null,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2.5),
                    decoration: BoxDecoration(
                      color: colors.primary.withAlpha(40),
                      borderRadius: BorderRadius.circular(5),
                      border: Border.all(color: colors.primary.withAlpha(80), width: 0.8),
                    ),
                    child: Text(
                      preset.style.toUpperCase(),
                      style: GoogleFonts.outfit(
                        fontSize: 9,
                        fontWeight: FontWeight.w800,
                        color: colors.primary,
                        letterSpacing: 0.5,
                      ),
                    ),
                  ),
                  Text(
                    durationStr,
                    style: GoogleFonts.outfit(
                      fontSize: 16,
                      fontWeight: FontWeight.w900,
                      color: isCurrent ? colors.primary : (isDark ? Colors.white : Colors.black87),
                    ),
                  ),
                ],
              ),
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    preset.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: GoogleFonts.outfit(
                      fontSize: 12.5,
                      fontWeight: FontWeight.bold,
                      color: isDark ? Colors.white : const Color(0xFF0F172A),
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    preset.subtitle,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: GoogleFonts.outfit(
                      fontSize: 10,
                      color: colors.textSecondary,
                    ),
                  ),
                ],
              ),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    isCurrent ? 'Broadcasting Now' : 'Click to Broadcast',
                    style: GoogleFonts.outfit(
                      fontSize: 9.5,
                      fontWeight: FontWeight.w600,
                      color: isCurrent ? colors.primary : colors.textMuted,
                    ),
                  ),
                  InkWell(
                    onTap: () => _openCountdownEditor(initial: preset),
                    borderRadius: BorderRadius.circular(4),
                    child: Padding(
                      padding: const EdgeInsets.all(3.0),
                      child: Icon(Icons.edit_outlined, size: 14, color: colors.textSecondary),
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
