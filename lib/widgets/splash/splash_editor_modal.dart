import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../../models/models.dart';
import '../../services/display_sync.dart';
import '../../services/display_theme_renderer.dart';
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
  late final TextEditingController _monogramController;
  late final ScrollController _galleryScrollController;
  late String _template;
  late String _imagePath;

  @override
  void initState() {
    super.initState();
    _nameController = TextEditingController(text: widget.initialSplash.name);
    _taglineController = TextEditingController(
      text: widget.initialSplash.tagline,
    );
    _monogramController = TextEditingController(
      text: widget.initialSplash.monogram,
    );
    _galleryScrollController = ScrollController();
    _template = widget.initialSplash.template;
    _imagePath = widget.initialSplash.imagePath;
  }

  @override
  void dispose() {
    _nameController.dispose();
    _taglineController.dispose();
    _monogramController.dispose();
    _galleryScrollController.dispose();
    super.dispose();
  }

  ChurchSplashInfo get _draft => ChurchSplashInfo(
    name: _nameController.text.trim().isEmpty
        ? 'Mcfan Outreach'
        : _nameController.text.trim(),
    tagline: _taglineController.text.trim().isEmpty
        ? 'Magnitude of Christ For All Nations Outreach'
        : _taglineController.text.trim(),
    monogram: _monogramController.text.trim().isEmpty
        ? 'M'
        : _monogramController.text.trim().characters.first,
    template: _template,
    imagePath: _imagePath,
    id: widget.initialSplash.id,
    // Motion is NOT editable here — it is the operator's global preference
    // (SplashMotionPreferences). These still have to round-trip, otherwise
    // saving a name/tagline edit resets them to the model defaults and
    // persists "animation off" onto this preset's saved row.
    animation: widget.initialSplash.animation,
    animationIntensity: widget.initialSplash.animationIntensity,
  );

  /// Rebuilds [builder] (and only it) when one of the three text controllers
  /// changes. Without this scope every keystroke re-ran the whole modal,
  /// including all 13 gallery thumbnails, each a full splash preview tree.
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
      () => nest(
        _taglineController,
        () => nest(_monogramController, () => builder(_draft)),
      ),
    );
  }

  void _scrollGallery(double delta) {
    _galleryScrollController.animateTo(
      (_galleryScrollController.offset + delta).clamp(
        0.0,
        _galleryScrollController.position.maxScrollExtent,
      ),
      duration: const Duration(milliseconds: 250),
      curve: Curves.easeOutCubic,
    );
  }

  void _handleSave() {
    widget.onSave(_draft);
    GlassSnackbar.show(
      context,
      type: SnackType.success,
      title: 'Splash Screen Saved',
      message: 'Template configuration updated.',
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

    return GlassModalShell(
      width: 720,
      icon: Icon(Icons.flare_rounded, color: colors.goldPrimary, size: 20),
      title: widget.title,
      subtitle: _template == 'giving'
          ? 'Shows your church giving link from Chancel Settings → Church Giving'
          : 'Customize title, subtitle, monogram & visual layout',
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
                  width: 280,
                  height: 180,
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
                      nameFontSize: 22,
                      taglineFontSize: 8.5,
                      emblemSize: 44,
                      decoration: stageDecoration,
                      padding: 16,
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
                              Icons.qr_code_2_rounded,
                              size: 20,
                              color: colors.goldPrimary,
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Text(
                                'This layout shows your church giving link '
                                'from Chancel Settings → Church Giving as a '
                                'QR code. It is for the congregation\'s '
                                'tithes and offerings, not a developer '
                                'donation. Title, subtitle and monogram are '
                                'not used here.',
                                style: OutfitStyle.get(
                                  fontSize: 12.5,
                                  height: 1.45,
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
                              hintText: 'Title / Church Name (e.g. The Word)',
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
                              hintText:
                                  'Subtitle / Tagline (e.g. MCFAN OUTREACH)',
                              prefixIcon: Icon(
                                Icons.format_quote_rounded,
                                size: 16,
                                color: colors.goldPrimary,
                              ),
                            ),
                          ),
                          const SizedBox(height: 10),
                          TextField(
                            controller: _monogramController,
                            maxLength: 1,
                            style: OutfitStyle.get(
                              fontSize: 13,
                              fontWeight: FontWeight.bold,
                              color: colors.textPrimary,
                            ),
                            decoration: glassInputDecoration(
                              context: context,
                              hintText: 'Monogram Emblem letter (e.g. M)',
                              prefixIcon: Icon(
                                Icons.text_fields_rounded,
                                size: 16,
                                color: colors.goldPrimary,
                              ),
                            ).copyWith(counterText: ''),
                          ),
                        ],
                      ),
              ),
            ],
          ),
          const SizedBox(height: 18),

          // Visual Style Gallery Header
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Row(
                children: [
                  Icon(
                    Icons.palette_outlined,
                    size: 14,
                    color: colors.goldPrimary,
                  ),
                  const SizedBox(width: 6),
                  Text(
                    'VISUAL DESIGN TEMPLATE',
                    style: OutfitStyle.get(
                      fontSize: 10,
                      fontWeight: FontWeight.bold,
                      letterSpacing: 0.5,
                      color: colors.textSecondary,
                    ),
                  ),
                ],
              ),
              Row(
                children: [
                  GlassIconButton(
                    icon: Icons.chevron_left,
                    size: 24,
                    iconSize: 16,
                    tooltip: 'Scroll Left',
                    onPressed: () => _scrollGallery(-280),
                  ),
                  const SizedBox(width: 6),
                  GlassIconButton(
                    icon: Icons.chevron_right,
                    size: 24,
                    iconSize: 16,
                    tooltip: 'Scroll Right',
                    onPressed: () => _scrollGallery(280),
                  ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 8),

          // Visual Style Gallery (Live Miniature Preview Cards, text-scoped)
          _draftTextScope(
            (draft) => SizedBox(
              height: 116,
              child: Scrollbar(
                controller: _galleryScrollController,
                thumbVisibility: true,
                child: ListView.separated(
                  controller: _galleryScrollController,
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.only(bottom: 6),
                  itemCount: kSplashTemplates.length,
                  separatorBuilder: (_, index) => const SizedBox(width: 10),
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

                        return GestureDetector(
                          onTap: () => setState(() => _template = t.id),
                          child: AnimatedContainer(
                            duration: const Duration(milliseconds: 160),
                            width: 135,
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
                                // Mini visual preview
                                Expanded(
                                  child: Padding(
                                    padding: const EdgeInsets.all(4),
                                    child: ClipRRect(
                                      borderRadius: BorderRadius.circular(7),
                                      child: SplashPreviewStage(
                                        logo: previewLogo,
                                        fontFamily: 'segoe',
                                        nameFontSize: 13,
                                        taglineFontSize: 5.5,
                                        emblemSize: 26,
                                        decoration: stageDecoration,
                                        padding: 6,
                                      ),
                                    ),
                                  ),
                                ),
                                // Template Name Label
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 6,
                                    vertical: 4,
                                  ),
                                  child: Text(
                                    t.label,
                                    style: OutfitStyle.get(
                                      fontSize: 10,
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
                        );
                      },
                    );
                  },
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

typedef LogoEditorModal = SplashEditorModal;
