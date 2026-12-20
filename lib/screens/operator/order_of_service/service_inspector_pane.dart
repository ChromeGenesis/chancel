import 'package:flutter/material.dart';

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
  final ValueChanged<ServiceCueItem>? onUpdateCue;

  /// Copies the selected cue in below itself (Ctrl+D in the run-sheet).
  final VoidCallback? onDuplicate;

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
    this.onUpdateCue,
    this.onDuplicate,
  });

  @override
  State<ServiceInspectorPane> createState() => ServiceInspectorPaneState();
}

class ServiceInspectorPaneState extends State<ServiceInspectorPane> {
  final TextEditingController _notesController = TextEditingController();
  final TextEditingController _titleController = TextEditingController();
  final TextEditingController _subtitleController = TextEditingController();

  bool _isEditingHeader = false;
  String? _loadedScriptureText;
  bool _isLoadingScripture = false;

  /// Monotonic counter for scripture resolutions. Selecting a new cue starts a
  /// fresh async load, so a slow earlier cue must not land last and repaint
  /// the inspector with wording for a cue that is no longer selected.
  int _scriptureLoadSeq = 0;

  @override
  void initState() {
    super.initState();
    _notesController.text = widget.cue?.notes ?? '';
    _titleController.text = widget.cue?.title ?? '';
    _subtitleController.text = widget.cue?.subtitle ?? '';
    _loadScriptureIfNeeded();
  }

  @override
  void didUpdateWidget(covariant ServiceInspectorPane oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.cue?.id != widget.cue?.id) {
      _notesController.text = widget.cue?.notes ?? '';
      _titleController.text = widget.cue?.title ?? '';
      _subtitleController.text = widget.cue?.subtitle ?? '';
      _isEditingHeader = false;
      _loadScriptureIfNeeded();
    } else if (!_isEditingHeader && oldWidget.cue != widget.cue) {
      _titleController.text = widget.cue?.title ?? '';
      _subtitleController.text = widget.cue?.subtitle ?? '';
    }
  }

  @override
  void dispose() {
    _notesController.dispose();
    _titleController.dispose();
    _subtitleController.dispose();
    super.dispose();
  }

  void _saveHeaderEdits() {
    final cue = widget.cue;
    if (cue == null || widget.onUpdateCue == null) return;
    final newTitle = _titleController.text.trim();
    final newSubtitle = _subtitleController.text.trim();
    if (newTitle.isNotEmpty &&
        (newTitle != cue.title || newSubtitle != cue.subtitle)) {
      widget.onUpdateCue!(cue.copyWith(title: newTitle, subtitle: newSubtitle));
    }
    setState(() => _isEditingHeader = false);
  }

  Future<void> _loadScriptureIfNeeded() async {
    final cue = widget.cue;
    if (cue == null || cue.type != ServiceCueType.scripture) return;

    final ref = cue.scriptureRef ?? cue.title;
    final translation = BibleEngine.displayTranslationCode(
      cue.translation ?? 'KJV',
    );

    // Hold the ref explicitly: this awaits a database/network resolution, and
    // by the time it returns the operator may have selected a different cue.
    final seq = ++_scriptureLoadSeq;
    setState(() => _isLoadingScripture = true);
    final verse = await BibleEngine.resolveVerse(
      ref,
      translation: translation,
      fallbackText: cue.subtitle.isNotEmpty
          ? cue.subtitle
          : 'Scripture reading',
    );

    // Both checks are load-bearing: the newest request wins, and the selected
    // cue must still be the one this resolution was issued for.
    if (isStaleScriptureResult(
      mounted: mounted,
      seq: seq,
      latestSeq: _scriptureLoadSeq,
      requestedCueId: cue.id,
      selectedCueId: widget.cue?.id,
    )) {
      return;
    }
    setState(() {
      _loadedScriptureText = verse?.text ?? cue.subtitle;
      _isLoadingScripture = false;
    });
  }

  /// Whether a finished scripture resolution must be discarded instead of
  /// repainting the inspector.
  ///
  /// Both conditions are load-bearing. [seq != latestSeq] stops a slow earlier
  /// selection winning the race; [requestedCueId != selectedCueId] is the
  /// belt-and-braces check for a resolution issued before the pane rebuilt,
  /// where the counter has already been reissued by a later selection.
  @visibleForTesting
  static bool isStaleScriptureResult({
    required bool mounted,
    required int seq,
    required int latestSeq,
    required String requestedCueId,
    required String? selectedCueId,
  }) => !mounted || seq != latestSeq || requestedCueId != selectedCueId;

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
            left: BorderSide(color: colors.border.withAlpha(isDark ? 30 : 20)),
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
          left: BorderSide(color: colors.border.withAlpha(isDark ? 30 : 20)),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Header with Inline Edit toggle
          Padding(
            padding: const EdgeInsets.all(14.0),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    const SectionLabel('CUE INSPECTOR'),
                    Row(
                      children: [
                        Text(
                          'Item ${widget.cueIndex + 1} of ${widget.totalCues}',
                          style: OutfitStyle.get(
                            fontSize: 11,
                            fontWeight: FontWeight.w600,
                            color: colors.textSecondary,
                          ),
                        ),
                        if (cue.type != ServiceCueType.song) ...[
                          const SizedBox(width: 6),
                          // Quick Edit Header Toggle Button for non-song cues
                          GlassIconButton(
                            icon: _isEditingHeader
                                ? Icons.check_rounded
                                : Icons.edit_outlined,
                            size: 22,
                            iconSize: 13,
                            tooltip: _isEditingHeader
                                ? 'Save Changes'
                                : 'Quick Edit Title / Subtitle',
                            onPressed: () {
                              if (_isEditingHeader) {
                                _saveHeaderEdits();
                              } else {
                                setState(() => _isEditingHeader = true);
                              }
                            },
                          ),
                        ],
                      ],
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
                if (_isEditingHeader) ...[
                  // Inline Title Editor
                  Container(
                    decoration: BoxDecoration(
                      color: colors.surface.withAlpha(isDark ? 140 : 180),
                      borderRadius: BorderRadius.circular(6),
                      border: Border.all(color: colors.primary.withAlpha(120)),
                    ),
                    child: TextField(
                      controller: _titleController,
                      autofocus: true,
                      style: OutfitStyle.get(
                        fontSize: 14,
                        fontWeight: FontWeight.bold,
                        color: colors.foreground,
                      ),
                      decoration: InputDecoration(
                        isDense: true,
                        hintText: 'Cue Title...',
                        hintStyle: OutfitStyle.get(
                          fontSize: 13,
                          color: colors.textSecondary,
                        ),
                        border: InputBorder.none,
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 6,
                        ),
                      ),
                      onSubmitted: (_) => _saveHeaderEdits(),
                    ),
                  ),
                  const SizedBox(height: 6),
                  // Inline Subtitle Editor
                  Container(
                    decoration: BoxDecoration(
                      color: colors.surface.withAlpha(isDark ? 140 : 180),
                      borderRadius: BorderRadius.circular(6),
                      border: Border.all(
                        color: colors.border.withAlpha(isDark ? 50 : 40),
                      ),
                    ),
                    child: TextField(
                      controller: _subtitleController,
                      style: OutfitStyle.get(
                        fontSize: 12,
                        color: colors.foreground,
                      ),
                      decoration: InputDecoration(
                        isDense: true,
                        hintText: 'Subtitle / Reference / Topic...',
                        hintStyle: OutfitStyle.get(
                          fontSize: 11,
                          color: colors.textSecondary,
                        ),
                        border: InputBorder.none,
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 6,
                        ),
                      ),
                      onSubmitted: (_) => _saveHeaderEdits(),
                    ),
                  ),
                ] else ...[
                  GestureDetector(
                    onDoubleTap: cue.type == ServiceCueType.song
                        ? null
                        : () => setState(() => _isEditingHeader = true),
                    child: Tooltip(
                      message: cue.type == ServiceCueType.song
                          ? ''
                          : 'Double click to quick edit',
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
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
                  onUpdateCue: widget.onUpdateCue,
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
                    style: OutfitStyle.get(
                      fontSize: 12,
                      color: colors.foreground,
                    ),
                    decoration: InputDecoration(
                      hintText:
                          'Add notes for worship leader, speaker, or tech...',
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
                        onPressed: widget.cueIndex > 0
                            ? widget.onPrevCue
                            : null,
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
                Row(
                  children: [
                    Expanded(
                      child: GlassButton(
                        label: widget.isLive
                            ? 'Broadcasting Live'
                            : 'Broadcast Live',
                        isPrimary: true,
                        icon: Icon(
                          widget.isLive
                              ? Icons.check_circle_rounded
                              : Icons.bolt_rounded,
                          size: 15,
                        ),
                        onPressed: widget.onFireLive,
                      ),
                    ),
                    if (widget.onDuplicate != null) ...[
                      const SizedBox(width: 8),
                      GlassIconButton(
                        // Not the copy glyph — see ServiceCueCard's menu item.
                        icon: Icons.control_point_duplicate,
                        size: 34,
                        iconSize: 15,
                        tooltip: 'Duplicate Cue  ·  Ctrl+D',
                        onPressed: widget.onDuplicate,
                      ),
                    ],
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
