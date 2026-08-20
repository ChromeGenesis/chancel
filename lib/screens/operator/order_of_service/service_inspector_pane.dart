import 'package:flutter/material.dart';

import '../../../models/models.dart';
import '../../../services/bible_engine.dart';
import '../../../services/theme_service.dart';
import '../../../widgets/glass_widgets.dart';
import 'cue_preview_pane.dart';

class ServiceInspectorPane extends StatefulWidget {
  final ServiceCueItem? cue;
  final int cueIndex;
  final int totalCues;
  final bool isLive;
  final VoidCallback onFireLive;
  final VoidCallback onPrevCue;
  final VoidCallback onNextCue;
  final ValueChanged<String> onUpdateNotes;

  const ServiceInspectorPane({
    super.key,
    required this.cue,
    required this.cueIndex,
    required this.totalCues,
    required this.isLive,
    required this.onFireLive,
    required this.onPrevCue,
    required this.onNextCue,
    required this.onUpdateNotes,
  });

  @override
  State<ServiceInspectorPane> createState() => _ServiceInspectorPaneState();
}

class _ServiceInspectorPaneState extends State<ServiceInspectorPane> {
  final TextEditingController _notesController = TextEditingController();

  String? _loadedScriptureText;
  bool _isLoadingScripture = false;

  @override
  void initState() {
    super.initState();
    _notesController.text = widget.cue?.notes ?? '';
    _loadScriptureIfNeeded();
  }

  @override
  void didUpdateWidget(covariant ServiceInspectorPane oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.cue?.id != widget.cue?.id) {
      _notesController.text = widget.cue?.notes ?? '';
      _loadScriptureIfNeeded();
    }
  }

  @override
  void dispose() {
    _notesController.dispose();
    super.dispose();
  }

  Future<void> _loadScriptureIfNeeded() async {
    final cue = widget.cue;
    if (cue == null || cue.type != ServiceCueType.scripture) return;

    final ref = cue.scriptureRef ?? cue.title;
    final translation = cue.translation ?? 'KJV';

    setState(() => _isLoadingScripture = true);
    final verse = await BibleEngine.resolveVerse(
      ref,
      translation: translation,
      fallbackText: cue.subtitle.isNotEmpty ? cue.subtitle : 'Scripture reading',
    );

    if (mounted) {
      setState(() {
        _loadedScriptureText = verse?.text ?? cue.subtitle;
        _isLoadingScripture = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final isDark = context.isDark;
    final cue = widget.cue;

    if (cue == null) {
      return Container(
        width: 320,
        decoration: BoxDecoration(
          color: colors.surface.withAlpha(isDark ? 90 : 130),
          border: Border(
            left: BorderSide(
              color: colors.border.withAlpha(isDark ? 30 : 20),
            ),
          ),
        ),
        alignment: Alignment.center,
        child: const MediaEmptyState(
          icon: Icons.playlist_play_rounded,
          title: 'No Cue Selected',
          subtitle: 'Select an item from the run-sheet to inspect and control.',
        ),
      );
    }

    return Container(
      width: 320,
      decoration: BoxDecoration(
        color: colors.surface.withAlpha(isDark ? 90 : 130),
        border: Border(
          left: BorderSide(
            color: colors.border.withAlpha(isDark ? 30 : 20),
          ),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Header
          Padding(
            padding: const EdgeInsets.all(14.0),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    const SectionLabel('CUE INSPECTOR'),
                    Text(
                      'Item ${widget.cueIndex + 1} of ${widget.totalCues}',
                      style: OutfitStyle.get(
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                        color: colors.textSecondary,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    PresetCategoryTag(
                      color: cue.type.color,
                      label: cue.type.label,
                      icon: cue.type.icon,
                    ),
                    const SizedBox(width: 8),
                    if (widget.isLive)
                      const LiveBadge.live()
                    else
                      const ArmedBadge(),
                  ],
                ),
                const SizedBox(height: 8),
                Text(
                  cue.title,
                  style: OutfitStyle.get(
                    fontSize: 15,
                    fontWeight: FontWeight.bold,
                    color: colors.foreground,
                  ),
                ),
                if (cue.subtitle.isNotEmpty) ...[
                  const SizedBox(height: 2),
                  Text(
                    cue.subtitle,
                    style: OutfitStyle.get(
                      fontSize: 12,
                      color: colors.textSecondary,
                    ),
                  ),
                ],
              ],
            ),
          ),

          const Divider(height: 1),

          // Scrollable Preview & Content
          Expanded(
            child: ListView(
              padding: const EdgeInsets.all(14.0),
              children: [
                CuePreviewPane(
                  cue: cue,
                  loadedScriptureText: _loadedScriptureText,
                  isLoadingScripture: _isLoadingScripture,
                ),
                const SizedBox(height: 16),

                // Stage / Operator Notes Editor
                Row(
                  children: [
                    Icon(
                      Icons.sticky_note_2_outlined,
                      size: 14,
                      color: colors.goldPrimary,
                    ),
                    const SizedBox(width: 6),
                    Text(
                      'Stage & Operator Notes',
                      style: OutfitStyle.get(
                        fontSize: 12,
                        fontWeight: FontWeight.bold,
                        color: colors.foreground,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                Container(
                  decoration: BoxDecoration(
                    color: colors.surface.withAlpha(isDark ? 120 : 160),
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(
                      color: colors.border.withAlpha(isDark ? 40 : 30),
                    ),
                  ),
                  child: TextField(
                    controller: _notesController,
                    maxLines: 3,
                    style: OutfitStyle.get(fontSize: 12, color: colors.foreground),
                    decoration: InputDecoration(
                      hintText: 'Add notes for worship leader, speaker, or tech...',
                      hintStyle: OutfitStyle.get(
                        fontSize: 12,
                        color: colors.textSecondary.withAlpha(140),
                      ),
                      border: InputBorder.none,
                      contentPadding: const EdgeInsets.all(10),
                    ),
                    onChanged: widget.onUpdateNotes,
                  ),
                ),
              ],
            ),
          ),

          const Divider(height: 1),

          // Transport Action Controls
          Padding(
            padding: const EdgeInsets.all(12.0),
            child: Column(
              children: [
                Row(
                  children: [
                    Expanded(
                      child: GlassButton(
                        label: 'Previous',
                        icon: const Icon(Icons.arrow_back_rounded, size: 14),
                        onPressed: widget.cueIndex > 0 ? widget.onPrevCue : null,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: GlassButton(
                        label: 'Next',
                        icon: const Icon(Icons.arrow_forward_rounded, size: 14),
                        onPressed: widget.cueIndex < widget.totalCues - 1
                            ? widget.onNextCue
                            : null,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                SizedBox(
                  width: double.infinity,
                  child: GlassButton(
                    label: widget.isLive ? 'Broadcasting Live' : '⚡ Broadcast Live',
                    isPrimary: true,
                    icon: Icon(
                      widget.isLive ? Icons.check_circle_rounded : Icons.bolt_rounded,
                      size: 15,
                    ),
                    onPressed: widget.onFireLive,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
