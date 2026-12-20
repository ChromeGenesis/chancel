import 'package:flutter/material.dart';

import '../../../services/bible_engine.dart';
import '../../../services/media_engine.dart';
import '../../../services/song_engine.dart';
import '../../../services/theme_service.dart';
import '../../../widgets/glass_widgets.dart';
import 'pickers/alert_cue_picker.dart';
import 'pickers/countdown_cue_picker.dart';
import 'pickers/media_cue_picker.dart';
import 'pickers/scripture_cue_picker.dart';
import 'pickers/song_cue_picker.dart';
import 'pickers/splash_cue_picker.dart';
import 'pickers/stage_cue_picker.dart';

class ServiceCueEditorModal extends StatefulWidget {
  final ServiceCueItem? initialCue;
  final ValueChanged<ServiceCueItem> onSave;

  const ServiceCueEditorModal({
    super.key,
    this.initialCue,
    required this.onSave,
  });

  static Future<void> show(
    BuildContext context, {
    ServiceCueItem? initialCue,
    required ValueChanged<ServiceCueItem> onSave,
  }) {
    return showDialog(
      context: context,
      barrierColor: Colors.black.withAlpha(120),
      builder: (ctx) =>
          ServiceCueEditorModal(initialCue: initialCue, onSave: onSave),
    );
  }

  @override
  State<ServiceCueEditorModal> createState() => _ServiceCueEditorModalState();
}

class _ServiceCueEditorModalState extends State<ServiceCueEditorModal> {
  final TextEditingController _titleController = TextEditingController();
  final TextEditingController _subtitleController = TextEditingController();
  final TextEditingController _durationController = TextEditingController();
  final TextEditingController _notesController = TextEditingController();

  late ServiceCueType _selectedType;
  String? _selectedSongId;
  String _selectedScriptureRef = 'John 3:16-18';
  String _selectedTranslation = 'KJV';
  int _selectedCountdownSeconds = 300;
  String? _selectedMediaId;
  String? _selectedMediaPath;
  String _selectedLogoPreset = 'emblem';

  @override
  void initState() {
    super.initState();
    final cue = widget.initialCue;
    _selectedType = cue?.type ?? ServiceCueType.song;
    _titleController.text = cue?.title ?? '';
    _subtitleController.text = cue?.subtitle ?? '';
    _durationController.text = (cue?.durationMinutes ?? 5).toString();
    _notesController.text = cue?.notes ?? '';

    if (cue != null) {
      _selectedSongId = cue.songId;
      _selectedScriptureRef = cue.scriptureRef ?? 'John 3:16-18';
      _selectedTranslation = BibleEngine.displayTranslationCode(
        cue.translation ?? 'KJV',
      );
      _selectedCountdownSeconds = cue.countdownSeconds ?? 300;
      _selectedMediaId = cue.mediaId;
      _selectedMediaPath = cue.mediaPath;
      _selectedLogoPreset = cue.logoTemplateId ?? 'emblem';
    } else {
      _applyDefaultTabValues(_selectedType);
    }
  }

  void _applyDefaultTabValues(ServiceCueType type) {
    switch (type) {
      case ServiceCueType.song:
        final songs = SongEngine.instance.songs;
        if (songs.isNotEmpty) {
          final s = songs.first;
          _selectedSongId = s.id;
          _titleController.text = s.title;
          _subtitleController.text = s.artist;
          _durationController.text = '8';
        }
        break;
      case ServiceCueType.scripture:
        _titleController.text = 'John 3:16-18';
        _subtitleController.text =
            'Congregational Reading ($_selectedTranslation)';
        _durationController.text = '4';
        break;
      case ServiceCueType.countdown:
        _titleController.text = 'Pre-Service Countdown (5m)';
        _subtitleController.text = 'Pre-Service Clock';
        _durationController.text = '5';
        _selectedCountdownSeconds = 300;
        break;
      case ServiceCueType.media:
        final mediaList = MediaEngine.instance.mediaList;
        if (mediaList.isNotEmpty) {
          final m = mediaList.first;
          _selectedMediaId = m.id;
          _selectedMediaPath = m.imagePath;
          _titleController.text = m.title;
          _subtitleController.text = m.category;
        } else {
          _titleController.text = 'Media Video / Graphic';
          _subtitleController.text = 'Media Library Asset';
        }
        _durationController.text = '5';
        break;
      case ServiceCueType.alert:
        _titleController.text =
            'Nursery Call: Parent of Baby #12 please come to the nursery';
        _subtitleController.text = 'Lower-Third Marquee Ticker';
        _durationController.text = '3';
        break;
      case ServiceCueType.logo:
        _selectedLogoPreset = 'emblem';
        _titleController.text = 'Sanctuary Church Emblem';
        _subtitleController.text =
            'Main church logo & sanctuary branding template';
        _durationController.text = '5';
        break;
      case ServiceCueType.header:
        _titleController.text = 'Welcome & Pastoral Greetings';
        _subtitleController.text = 'Guest Reception & Announcements';
        _durationController.text = '5';
        break;
    }
  }

  @override
  void dispose() {
    _titleController.dispose();
    _subtitleController.dispose();
    _durationController.dispose();
    _notesController.dispose();
    super.dispose();
  }

  void _handleSave() {
    final title = _titleController.text.trim();
    if (title.isEmpty) {
      GlassSnackbar.show(
        context,
        type: SnackType.warning,
        title: 'Title Required',
        message: 'Please enter a title or select an item.',
      );
      return;
    }

    final duration = int.tryParse(_durationController.text.trim()) ?? 5;
    final now = DateTime.now().millisecondsSinceEpoch;
    final id = widget.initialCue?.id ?? 'cue_$now';

    Map<String, dynamic> payload = {};
    switch (_selectedType) {
      case ServiceCueType.song:
        payload = {'songId': _selectedSongId};
        break;
      case ServiceCueType.scripture:
        payload = {
          'scriptureRef': _selectedScriptureRef.isNotEmpty
              ? _selectedScriptureRef
              : title,
          'translation': _selectedTranslation,
        };
        break;
      case ServiceCueType.countdown:
        payload = {'countdownSeconds': _selectedCountdownSeconds};
        break;
      case ServiceCueType.media:
        payload = {
          'mediaId': _selectedMediaId,
          'mediaPath': _selectedMediaPath,
        };
        break;
      case ServiceCueType.alert:
        payload = {'alertText': title};
        break;
      case ServiceCueType.logo:
        payload = {'logoTemplateId': _selectedLogoPreset};
        break;
      case ServiceCueType.header:
        payload = {};
        break;
    }

    final item = ServiceCueItem(
      id: id,
      type: _selectedType,
      title: title,
      subtitle: _subtitleController.text.trim(),
      durationMinutes: duration,
      notes: _notesController.text.trim(),
      isCompleted: widget.initialCue?.isCompleted ?? false,
      payload: payload,
    );

    widget.onSave(item);
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final isDark = context.isDark;

    return GlassModalShell(
      width: 720,
      maxHeight: 640,
      icon: Icon(
        widget.initialCue == null ? Icons.add_circle_outline : Icons.edit_note,
        color: colors.primary,
        size: 22,
      ),
      title: widget.initialCue == null
          ? 'Add Service Item'
          : 'Edit Service Cue',
      subtitle: 'Configure cue type, asset binding, stage notes, and duration',
      actions: [
        GlassButton(
          label: 'Cancel',
          onPressed: () => Navigator.of(context).pop(),
        ),
        const SizedBox(width: 8),
        GlassButton(
          label: widget.initialCue == null ? 'Add to Service' : 'Save Changes',
          isPrimary: true,
          icon: const Icon(Icons.check, size: 15),
          onPressed: _handleSave,
        ),
      ],
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Category Type Tabs
          Row(
            children: ServiceCueType.values.map((type) {
              final isSelected = _selectedType == type;
              return Expanded(
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 2.5),
                  child: HoverBuilder(
                    builder: (context, isHovered) {
                      return GestureDetector(
                        onTap: () {
                          if (_selectedType != type) {
                            setState(() {
                              _selectedType = type;
                              if (widget.initialCue == null ||
                                  widget.initialCue?.type != type) {
                                _applyDefaultTabValues(type);
                              }
                            });
                          }
                        },
                        child: AnimatedContainer(
                          duration: const Duration(milliseconds: 140),
                          padding: const EdgeInsets.symmetric(vertical: 7),
                          decoration: BoxDecoration(
                            color: isSelected
                                ? type.color.withAlpha(isDark ? 50 : 40)
                                : isHovered
                                ? colors.surface.withAlpha(isDark ? 140 : 180)
                                : colors.surface.withAlpha(isDark ? 80 : 120),
                            borderRadius: BorderRadius.circular(8),
                            border: Border.all(
                              color: isSelected
                                  ? type.color
                                  : colors.border.withAlpha(isDark ? 40 : 30),
                              width: isSelected ? 1.4 : 1.0,
                            ),
                          ),
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Icon(
                                type.icon,
                                size: 13.5,
                                color: isSelected
                                    ? type.color
                                    : colors.textSecondary,
                              ),
                              const SizedBox(width: 5),
                              Flexible(
                                child: Text(
                                  type.label,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: OutfitStyle.get(
                                    fontSize: 11.5,
                                    fontWeight: isSelected
                                        ? FontWeight.bold
                                        : FontWeight.w500,
                                    color: isSelected
                                        ? colors.foreground
                                        : colors.textSecondary,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      );
                    },
                  ),
                ),
              );
            }).toList(),
          ),
          const SizedBox(height: 14),

          // Sub-Picker Area based on Type
          Container(
            height: 210,
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: colors.surface.withAlpha(isDark ? 100 : 140),
              borderRadius: BorderRadius.circular(10),
              border: Border.all(
                color: colors.border.withAlpha(isDark ? 40 : 30),
              ),
            ),
            child: _buildTypePicker(context),
          ),
          const SizedBox(height: 14),

          // Title & Subtitle Row
          Row(
            children: [
              Expanded(
                flex: 3,
                child: GlassInput(
                  label: 'Item Title / Heading',
                  controller: _titleController,
                  placeholder: 'e.g. Goodness of God, John 3:16...',
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                flex: 2,
                child: GlassInput(
                  label: 'Subtitle / Minister',
                  controller: _subtitleController,
                  placeholder: 'e.g. Bethel Music / Pastor David',
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),

          // Duration & Stage Notes Row
          Row(
            children: [
              SizedBox(
                width: 120,
                child: GlassInput(
                  label: 'Duration (Min)',
                  controller: _durationController,
                  placeholder: '5',
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: GlassInput(
                  label: 'Stage Notes & Operator Cues',
                  controller: _notesController,
                  placeholder:
                      'e.g. Repeat chorus 2x, keep low background lights...',
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildTypePicker(BuildContext context) {
    switch (_selectedType) {
      case ServiceCueType.song:
        return SongCuePicker(
          selectedSongId: _selectedSongId,
          onSongSelected: (song) {
            setState(() {
              _selectedSongId = song.id;
              _titleController.text = song.title;
              _subtitleController.text = song.artist;
            });
          },
        );

      case ServiceCueType.scripture:
        return ScriptureCuePicker(
          selectedScriptureRef: _selectedScriptureRef,
          selectedTranslation: _selectedTranslation,
          onRefChanged: (val) {
            _selectedScriptureRef = val;
            _titleController.text = val;
          },
          onTranslationChanged: (val) {
            setState(() => _selectedTranslation = val);
          },
          onPresetSelected: (ref, subtitle) {
            setState(() {
              _selectedScriptureRef = ref;
              _titleController.text = ref;
              _subtitleController.text = subtitle;
            });
          },
        );

      case ServiceCueType.countdown:
        return CountdownCuePicker(
          selectedSeconds: _selectedCountdownSeconds,
          onPresetSelected: (seconds, title, durationMin) {
            setState(() {
              _selectedCountdownSeconds = seconds;
              _titleController.text = title;
              _durationController.text = durationMin.toString();
            });
          },
        );

      case ServiceCueType.media:
        return MediaCuePicker(
          selectedMediaId: _selectedMediaId,
          onMediaSelected: (media) {
            setState(() {
              _selectedMediaId = media.id;
              _selectedMediaPath = media.imagePath;
              _titleController.text = media.title;
              _subtitleController.text = media.category;
            });
          },
        );

      case ServiceCueType.alert:
        return AlertCuePicker(
          currentTitle: _titleController.text,
          onAlertSelected: (alertText) {
            setState(() {
              _titleController.text = alertText;
              _subtitleController.text = 'Lower-Third Marquee Ticker';
            });
          },
        );

      case ServiceCueType.splash:
        return SplashCuePicker(
          selectedSplashPreset: _selectedLogoPreset,
          onPresetSelected: (preset) {
            setState(() {
              _selectedLogoPreset = preset.id;
              _titleController.text = preset.title;
              _subtitleController.text = preset.subtitle;
              _durationController.text = '5';
            });
          },
        );

      case ServiceCueType.header:
        return StageCuePicker(
          currentTitle: _titleController.text,
          onPresetSelected: (preset) {
            setState(() {
              _titleController.text = preset.title;
              _subtitleController.text = preset.subtitle;
              _durationController.text = preset.duration.toString();
            });
          },
        );
    }
  }
}
