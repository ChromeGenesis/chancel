import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../../models/models.dart';
import '../../services/display_sync.dart';
import '../../services/display_theme_renderer.dart';
import '../../services/splash_photo_picker.dart';
import '../../services/splash_templates.dart';
import '../../services/theme_service.dart';
import '../glass_widgets.dart';
import 'splash_preview_stage.dart';

/// Single source of truth for creating and editing church splash screens.
///
/// Features a live interactive preview, structured text fields, and a visual
/// style gallery so operators can see every design layout directly.
class SplashEditorModal extends StatefulWidget {
  final ChurchSplashInfo initialSplash;
  final String title;
  final ValueChanged<ChurchSplashInfo> onSave;

  const SplashEditorModal({
    super.key,
    required this.initialSplash,
    required this.title,
    required this.onSave,
  });

  static Future<void> show(
    BuildContext context, {
    required ChurchSplashInfo initialSplash,
    required String title,
    required ValueChanged<ChurchSplashInfo> onSave,
  }) {
    return showDialog(
      context: context,
      barrierColor: Colors.black.withAlpha(190),
      builder: (ctx) => SplashEditorModal(
        initialSplash: initialSplash,
        title: title,
        onSave: onSave,
      ),
    );
  }

  @override
  State<SplashEditorModal> createState() => _SplashEditorModalState();
}

class _SplashEditorModalState extends State<SplashEditorModal> {
  late final TextEditingController _nameController;
  late final TextEditingController _taglineController;
  late String _template;
  late String _imagePath;

  @override
  void initState() {
    super.initState();
    _nameController = TextEditingController(text: widget.initialSplash.name);
    _taglineController = TextEditingController(
      text: widget.initialSplash.tagline,
    );
    _template = widget.initialSplash.template;
    _imagePath = widget.initialSplash.imagePath;
  }

  @override
  void dispose() {
    _nameController.dispose();
    _taglineController.dispose();
    super.dispose();
  }

  ChurchSplashInfo get _draft => ChurchSplashInfo(
    name: _nameController.text.trim().isEmpty
        ? 'Mcfan Outreach'
        : _nameController.text.trim(),
    tagline: _taglineController.text.trim().isEmpty
        ? 'Magnitude of Christ For All Nations Outreach'
        : _taglineController.text.trim(),
    // The monogram is retired from the UI; layouts draw their own cross.
    // Preserve the stored value so existing template rows keep their shape.
    monogram: widget.initialSplash.monogram,
    template: _template,
    imagePath: _imagePath,
    // A built-in's id is its layout. Keeping the previous id while changing
    // the layout is what let the live splash say `giving` while its id said
    // `tpl-clean`, so the next Edit opened the retired layout. Custom
    // templates keep their stable custom id.
    id: widget.initialSplash.id.startsWith('tpl-')
        ? 'tpl-$_template'
        : widget.initialSplash.id,
    // Motion is NOT editable here — it is the operator's global preference
    // (SplashMotionPreferences). These still have to round-trip, otherwise
    // saving a name/tagline edit resets them to the model defaults and
    // persists "animation off" onto this preset's saved row.
    animation: widget.initialSplash.animation,
    animationIntensity: widget.initialSplash.animationIntensity,
  );

  /// Rebuilds [builder] (and only it) when one of the text controllers
  /// changes. Without this scope every keystroke re-ran the whole modal,
  /// including all gallery thumbnails, each a full splash preview tree.
  Widget _draftTextScope(Widget Function(ChurchSplashInfo draft) builder) {
    Widget nest(
      ValueListenable<TextEditingValue> listenable,
      Widget Function() next,
    ) {
      return ValueListenableBuilder<TextEditingValue>(
        valueListenable: listenable,
        builder: (_, _, _) => next(),
      );
    }

    return nest(
      _nameController,
      () => nest(_taglineController, () => builder(_draft)),
    );
  }

  /// Layouts with an emblem slot can show the church's own logo instead of
  /// the built-in cross. The other layouts use rules/beams and have no slot.
  bool get _layoutUsesLogo => const {
    'cross_clean',
    'crest_diamond',
    'emblem',
    'badge',
  }.contains(_template);

  Future<void> _pickLogo() async {
    final path = await pickAndStoreLogoPhoto();
    if (!mounted || path == null) return;
    setState(() => _imagePath = path);
  }

  Widget _logoPicker(BuildContext context) {
    final colors = context.colors;
    final hasLogo = _imagePath.isNotEmpty;
    return Row(
      children: [
        Container(
          width: 40,
          height: 40,
          clipBehavior: Clip.antiAlias,
          decoration: BoxDecoration(
            color: colors.surfaceVariant.withAlpha(context.isDark ? 120 : 160),
            borderRadius: BorderRadius.circular(9),
            border: Border.all(color: colors.border.withAlpha(70)),
          ),
          child: hasLogo
              ? Image.file(
                  File(_imagePath),
                  fit: BoxFit.cover,
                  filterQuality: FilterQuality.high,
                  errorBuilder: (_, _, _) => Icon(
                    Icons.broken_image_outlined,
                    size: 18,
                    color: colors.textMuted,
                  ),
                )
              : Icon(
                  Icons.add_photo_alternate_outlined,
                  size: 19,
                  color: colors.goldPrimary,
                ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Text(
            hasLogo
                ? 'Your logo replaces the cross in this layout.'
                : 'Use your church logo in place of the cross.',
            style: OutfitStyle.get(
              fontSize: 11.5,
              height: 1.4,
              color: colors.textSecondary,
            ),
          ),
        ),
        const SizedBox(width: 8),
        GlassButton(
          label: hasLogo ? 'Change' : 'Choose logo',
          onPressed: _pickLogo,
        ),
        if (hasLogo) ...[
          const SizedBox(width: 2),
          IconButton(
            tooltip: 'Remove logo',
            visualDensity: VisualDensity.compact,
            icon: Icon(Icons.close_rounded, size: 15, color: colors.textMuted),
            onPressed: () => setState(() => _imagePath = ''),
          ),
        ],
      ],
    );
  }

  void _handleSave() {
    widget.onSave(_draft);
    GlassSnackbar.show(
      context,
      type: SnackType.success,
      title: 'Splash saved',
      message: 'Your changes are ready.',
    );
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    // Previews stage the lockup on the live display theme's backdrop —
    // the same surface the template deck and the projector use.
    final stageDecoration = DisplayThemeRenderer.getThemeDecoration(
      DisplaySyncService.instance.state.theme,
    );
    // Built-ins are identified by the layout being edited, so the header must
    // follow the selection. Custom templates keep their saved name.
    final title = widget.initialSplash.id.startsWith('tpl-')
        ? 'Edit ${splashTemplateById(_template).label}'
        : widget.title;

    return GlassModalShell(
      width: 780,
      // The Facade family adds another row of previews; scroll the body rather
      // than clipping the gallery on an 860 px operator window.
      scrollable: true,
      icon: Icon(Icons.flare_rounded, color: colors.goldPrimary, size: 20),
      title: title,
      subtitle: _template == 'giving'
          ? 'Set in Settings → Church Giving'
          : 'Edit the words and layout',
      actions: [
        GlassButton(
          label: 'Cancel',
          onPressed: () => Navigator.of(context).pop(),
        ),
        const SizedBox(width: 8),
        GlassButton(
          label: 'Save Splash',
          isPrimary: true,
          icon: const Icon(Icons.check, size: 14),
          onPressed: _handleSave,
        ),
      ],
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Top row: Large Live Preview + Text Customization Fields
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Large Interactive Preview Frame (text-scoped rebuild)
              _draftTextScope(
                (draft) => Container(
                  width: 304,
                  height: 171,
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(
                      color: colors.goldPrimary.withAlpha(80),
                      width: 1.2,
                    ),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withAlpha(120),
                        blurRadius: 16,
                        offset: const Offset(0, 4),
                      ),
                    ],
                  ),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(11),
                    child: SplashPreviewStage(
                      logo: draft,
                      fontFamily: 'segoe',
                      nameFontSize: 28,
                      taglineFontSize: 10.5,
                      emblemSize: 56,
                      decoration: stageDecoration,
                      padding: 14,
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 16),

              // Fields Column
              Expanded(
                child: _template == 'giving'
                    ? Container(
                        padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(
                          color: colors.goldPrimary.withAlpha(16),
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(
                            color: colors.goldPrimary.withAlpha(55),
                          ),
                        ),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Icon(
                              Icons.volunteer_activism_outlined,
                              size: 20,
                              color: colors.goldPrimary,
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Text(
                                'Uses your Church Giving details.\n'
                                'Title and subtitle are hidden here.',
                                style: OutfitStyle.get(
                                  fontSize: 12.5,
                                  height: 1.5,
                                  color: colors.textSecondary,
                                ),
                              ),
                            ),
                          ],
                        ),
                      )
                    : Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          TextField(
                            controller: _nameController,
                            style: OutfitStyle.get(
                              fontSize: 13,
                              fontWeight: FontWeight.w600,
                              color: colors.textPrimary,
                            ),
                            decoration: glassInputDecoration(
                              context: context,
                              hintText: 'Title (e.g. The Word)',
                              prefixIcon: Icon(
                                Icons.badge_outlined,
                                size: 16,
                                color: colors.goldPrimary,
                              ),
                            ),
                          ),
                          const SizedBox(height: 10),
                          TextField(
                            controller: _taglineController,
                            style: OutfitStyle.get(
                              fontSize: 12,
                              color: colors.textPrimary,
                            ),
                            decoration: glassInputDecoration(
                              context: context,
                              hintText: 'Subtitle (e.g. Sunday Service)',
                              prefixIcon: Icon(
                                Icons.format_quote_rounded,
                                size: 16,
                                color: colors.goldPrimary,
                              ),
                            ),
                          ),
                          const SizedBox(height: 12),
                          if (_layoutUsesLogo)
                            _logoPicker(context)
                          else
                            Row(
                              children: [
                                Icon(
                                  Icons.auto_awesome_rounded,
                                  size: 14,
                                  color: colors.goldPrimary,
                                ),
                                const SizedBox(width: 7),
                                Expanded(
                                  child: Text(
                                    'This layout draws its own ornament — '
                                    'no extra emblem to add.',
                                    style: OutfitStyle.get(
                                      fontSize: 11.5,
                                      height: 1.4,
                                      color: colors.textSecondary,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                        ],
                      ),
              ),
            ],
          ),
          const SizedBox(height: 14),

          // Layout picker: the line-drawn Facade family and the remaining
          // built-ins share one grid; the shell scrolls when they need it.
          Row(
            children: [
              Icon(Icons.palette_outlined, size: 15, color: colors.goldPrimary),
              const SizedBox(width: 7),
              Text(
                'Choose a layout',
                style: OutfitStyle.get(
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                  color: colors.textPrimary,
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),

          // Layout gallery. Built-ins in a 3-column grid, each with a
          // readable miniature of its own lockup.
          _draftTextScope(
            (draft) => GridView.builder(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              itemCount: kSplashTemplates.length,
              gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: 3,
                crossAxisSpacing: 10,
                mainAxisSpacing: 10,
                childAspectRatio: 1.9,
              ),
              itemBuilder: (context, idx) {
                final t = kSplashTemplates[idx];
                final isSelected = _template == t.id;
                final previewLogo = draft.copyWith(template: t.id);

                return HoverBuilder(
                  builder: (context, isHovered) {
                    final borderColor = isSelected
                        ? colors.goldPrimary
                        : isHovered
                        ? colors.border.withAlpha(100)
                        : colors.border.withAlpha(35);

                    return Tooltip(
                      message: t.description,
                      waitDuration: const Duration(milliseconds: 450),
                      child: Semantics(
                        button: true,
                        selected: isSelected,
                        label: '${t.label} layout',
                        child: GestureDetector(
                          onTap: () => setState(() => _template = t.id),
                          child: Stack(
                            children: [
                              AnimatedContainer(
                                duration: const Duration(milliseconds: 160),
                                decoration: BoxDecoration(
                                  color: colors.surface.withAlpha(
                                    context.isDark ? 140 : 190,
                                  ),
                                  borderRadius: BorderRadius.circular(10),
                                  border: Border.all(
                                    color: borderColor,
                                    width: isSelected ? 1.6 : 1.0,
                                  ),
                                  boxShadow: [
                                    BoxShadow(
                                      color: Colors.black.withAlpha(
                                        isSelected ? 110 : 50,
                                      ),
                                      blurRadius: isSelected ? 8 : 4,
                                    ),
                                  ],
                                ),
                                child: Column(
                                  children: [
                                    Expanded(
                                      child: Padding(
                                        padding: const EdgeInsets.all(5),
                                        child: ClipRRect(
                                          borderRadius: BorderRadius.circular(
                                            7,
                                          ),
                                          child: SplashPreviewStage(
                                            logo: previewLogo,
                                            fontFamily: 'segoe',
                                            nameFontSize: 20,
                                            taglineFontSize: 8,
                                            emblemSize: 40,
                                            decoration: stageDecoration,
                                            padding: 6,
                                          ),
                                        ),
                                      ),
                                    ),
                                    Padding(
                                      padding: const EdgeInsets.fromLTRB(
                                        6,
                                        2,
                                        6,
                                        7,
                                      ),
                                      child: Text(
                                        t.label,
                                        style: OutfitStyle.get(
                                          fontSize: 11,
                                          fontWeight: isSelected
                                              ? FontWeight.bold
                                              : FontWeight.w500,
                                          color: isSelected
                                              ? colors.goldPrimary
                                              : colors.textPrimary,
                                        ),
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              if (isSelected)
                                Positioned(
                                  top: 7,
                                  right: 7,
                                  child: Container(
                                    width: 18,
                                    height: 18,
                                    decoration: BoxDecoration(
                                      color: colors.goldPrimary,
                                      shape: BoxShape.circle,
                                      boxShadow: [
                                        BoxShadow(
                                          color: Colors.black.withAlpha(80),
                                          blurRadius: 5,
                                        ),
                                      ],
                                    ),
                                    child: const Icon(
                                      Icons.check_rounded,
                                      size: 12,
                                      color: Color(0xFF0A0A0A),
                                    ),
                                  ),
                                ),
                            ],
                          ),
                        ),
                      ),
                    );
                  },
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

typedef LogoEditorModal = SplashEditorModal;
