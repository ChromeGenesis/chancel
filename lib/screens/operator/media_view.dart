import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../models/models.dart';
import '../../services/display_sync.dart';
import '../../services/display_theme_renderer.dart';
import '../../services/logo_photo_picker.dart';
import '../../services/logo_templates.dart';
import '../../services/media_engine.dart';
import '../../services/theme_service.dart';
import '../../widgets/church_logo_view.dart';
import '../../widgets/glass_widgets.dart';
import '../../widgets/logo_editor_modal.dart';
import '../../widgets/slide_editor_modal.dart';

class MediaView extends StatefulWidget {
  final VoidCallback onRefresh;

  const MediaView({super.key, required this.onRefresh});

  @override
  State<MediaView> createState() => _MediaViewState();
}

class _MediaViewState extends State<MediaView> {
  bool _showTemplates = false;

  /// Attaches a picked photo to the currently-applied template card — and
  /// only that card. Every template owns its own photo, so a photo chosen
  /// while on Blank stays on Blank (it never leaks onto Church Photo).
  Future<void> _attachPhotoToActive(String path) async {
    final store = LogoTemplateStore.instance;
    final displaySync = DisplaySyncService.instance;
    final active =
        store.byId(displaySync.state.churchLogo.id) ??
        (store.templates.isNotEmpty ? store.templates.first : null);
    if (active == null) return;
    final updated = active.copyWith(imagePath: path);
    await store.updateTemplate(updated);
    displaySync.updateChurchLogo(updated);
    displaySync.showLogo();
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        // Tab toggle: the media library and the logo template deck are two
        // views over the same presentation assets.
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            GlassSegmentedControl<bool>(
              selectedValue: _showTemplates,
              children: {
                false: const Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.slideshow, size: 14),
                    SizedBox(width: 6),
                    Text('Media Library'),
                  ],
                ),
                true: const Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.auto_awesome, size: 14),
                    SizedBox(width: 6),
                    Text('Logo Templates'),
                  ],
                ),
              },
              onValueChanged: (v) => setState(() => _showTemplates = v),
            ),
            if (!_showTemplates)
              GlassButton(
                icon: const Icon(Icons.add, size: 14),
                label: 'New Custom Slide',
                isPrimary: true,
                onPressed: () {
                  SlideEditorModal.show(
                    context,
                    onSlideSaved: widget.onRefresh,
                  );
                },
              )
            else
              _PickPhotoButton(onPhotoPicked: _attachPhotoToActive),
          ],
        ),
        const SizedBox(height: 12),
        Expanded(
          child: _showTemplates
              ? const _LogoDeck()
              : _MediaLibraryGrid(onRefresh: widget.onRefresh),
        ),
      ],
    );
  }
}

/// Small button that opens the native image picker for the church photo.
class _PickPhotoButton extends StatelessWidget {
  final ValueChanged<String> onPhotoPicked;

  const _PickPhotoButton({required this.onPhotoPicked});

  @override
  Widget build(BuildContext context) {
    return GlassButton(
      icon: const Icon(Icons.photo_library_outlined, size: 14),
      label: 'Choose Photo…',
      isPrimary: true,
      onPressed: () async {
        final path = await pickAndStoreLogoPhoto();
        if (path != null) onPhotoPicked(path);
      },
    );
  }
}

/// Grid of logo templates. Every card is an independent template — its own
/// name, tagline, style and photo — so editing one card never affects
/// another. Tapping a card puts it on the projector (same as pressing LOGO);
/// custom templates can also be deleted. The trailing card creates a
/// brand-new template.
class _LogoDeck extends StatefulWidget {
  const _LogoDeck();

  @override
  State<_LogoDeck> createState() => _LogoDeckState();
}

class _LogoDeckState extends State<_LogoDeck> {
  final DisplaySyncService _displaySync = DisplaySyncService.instance;
  final LogoTemplateStore _store = LogoTemplateStore.instance;

  @override
  void initState() {
    super.initState();
    _displaySync.addListener(_onSyncChanged);
    _store.addListener(_onSyncChanged);
  }

  @override
  void dispose() {
    _displaySync.removeListener(_onSyncChanged);
    _store.removeListener(_onSyncChanged);
    super.dispose();
  }

  void _onSyncChanged() {
    if (mounted) setState(() {});
  }

  bool get _isLogoLive {
    final state = _displaySync.state;
    return state.isLive &&
        state.contentType == ContentType.logo &&
        !state.isBlack &&
        !state.isClear;
  }

  void _apply(ChurchLogoInfo logo) {
    _displaySync.updateChurchLogo(logo);
    _displaySync.showLogo();
  }

  Future<void> _edit(ChurchLogoInfo logo) async {
    final isBuiltIn = logo.id.startsWith('tpl-');
    final style = logoTemplateById(logo.template);
    await LogoEditorModal.show(
      context,
      initialLogo: logo,
      title: isBuiltIn ? 'Edit ${style.label}' : 'Edit ${logo.name}',
      onSave: (edited) async {
        await _store.updateTemplate(edited);
        _apply(edited);
      },
    );
  }

  Future<void> _delete(ChurchLogoInfo logo) async {
    final confirmed = await showDialog<bool>(
      context: context,
      barrierColor: Colors.black.withAlpha(180),
      builder: (ctx) => AlertDialog(
        backgroundColor: ctx.colors.surface,
        title: Text(
          'Delete "${logo.name}"?',
          style: GoogleFonts.outfit(fontSize: 15, color: ctx.colors.foreground),
        ),
        content: Text(
          'This saved logo template will be removed. This cannot be undone.',
          style: GoogleFonts.outfit(
            fontSize: 12,
            color: ctx.colors.textSecondary,
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: Text('Cancel', style: GoogleFonts.outfit(fontSize: 12)),
          ),
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: Text(
              'Delete',
              style: GoogleFonts.outfit(
                fontSize: 12,
                color: ctx.colors.roseDanger,
              ),
            ),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    await _store.deleteTemplate(logo.id);
    // If the deleted template was on the projector, fall back to the first
    // remaining one so the screen never shows a stale config.
    if (_displaySync.state.churchLogo.id == logo.id) {
      final next = _store.templates.isNotEmpty ? _store.templates.first : null;
      if (next != null) {
        _apply(next);
      }
    }
  }

  Future<void> _createNewTemplate() async {
    final active =
        _store.byId(_displaySync.state.churchLogo.id) ??
        (_store.templates.isNotEmpty ? _store.templates.first : null);
    await LogoEditorModal.show(
      context,
      initialLogo: active ?? ChurchLogoInfo(),
      title: 'New Logo Template',
      onSave: (logo) async {
        final saved = await _store.addTemplate(logo);
        _apply(saved);
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    if (!_store.isLoaded) {
      return const Center(
        child: SizedBox(
          width: 22,
          height: 22,
          child: CircularProgressIndicator(strokeWidth: 2),
        ),
      );
    }

    final state = _displaySync.state;
    final templates = _store.templates;
    final isLogoLive = _isLogoLive;

    return GridView.builder(
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 3,
        crossAxisSpacing: 12,
        mainAxisSpacing: 12,
        childAspectRatio: 1.15,
      ),
      // All templates + the "new template" card.
      itemCount: templates.length + 1,
      itemBuilder: (ctx, idx) {
        if (idx < templates.length) {
          final tpl = templates[idx];
          final style = logoTemplateById(tpl.template);
          final isActive = state.churchLogo.id == tpl.id && isLogoLive;
          final isBuiltIn = tpl.id.startsWith('tpl-');
          final noPhoto = tpl.template == 'photo' && !tpl.hasPhoto;
          final blankWithPhoto = tpl.template == 'blank' && tpl.hasPhoto;
          return _TemplateCard(
            label: isBuiltIn ? style.label : tpl.name,
            icon: style.icon,
            description: noPhoto
                ? 'No photo set — use Choose Photo'
                : blankWithPhoto
                ? 'Full-bleed photo, no text'
                : style.description,
            noPhoto: noPhoto,
            isActive: isActive,
            badge: isBuiltIn ? null : 'CUSTOM',
            preview: ChurchLogoView(
              logo: tpl,
              fontFamily: state.theme.fontFamily,
              nameFontSize: 16,
              taglineFontSize: 6.5,
              emblemSize: 30,
            ),
            onTap: () => _apply(tpl),
            onEdit: () => _edit(tpl),
            onDelete: isBuiltIn ? null : () => _delete(tpl),
          );
        }

        // Trailing "new template" card.
        return _NewTemplateCard(onTap: _createNewTemplate);
      },
    );
  }
}

/// One logo deck card: a live preview on a dark projector canvas, an edit
/// action, and (for saved custom templates) a delete action.
class _TemplateCard extends StatelessWidget {
  final String label;
  final IconData icon;
  final String description;
  final bool noPhoto;
  final bool isActive;
  final Widget preview;
  final VoidCallback onTap;
  final VoidCallback onEdit;
  final VoidCallback? onDelete;
  final String? badge;

  const _TemplateCard({
    required this.label,
    required this.icon,
    required this.description,
    required this.isActive,
    required this.preview,
    required this.onTap,
    required this.onEdit,
    this.onDelete,
    this.noPhoto = false,
    this.badge,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      child: GestureDetector(
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          padding: const EdgeInsets.all(10),
          decoration: BoxDecoration(
            color: colors.surface.withAlpha(context.isDark ? 120 : 180),
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: isActive
                  ? colors.primary
                  : colors.border.withAlpha(context.isDark ? 45 : 25),
              width: isActive ? 2.0 : 1.0,
            ),
            boxShadow: isActive
                ? [
                    BoxShadow(
                      color: colors.primary.withAlpha(90),
                      blurRadius: 16,
                      offset: const Offset(0, 4),
                    ),
                  ]
                : [
                    BoxShadow(
                      color: Colors.black.withAlpha(90),
                      blurRadius: 8,
                      offset: const Offset(0, 2),
                    ),
                  ],
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(icon, size: 15, color: colors.goldPrimary),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      label.toUpperCase(),
                      style: GoogleFonts.outfit(
                        fontWeight: FontWeight.bold,
                        fontSize: 10,
                        letterSpacing: 0.4,
                        color: Colors.white,
                      ),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  if (badge != null) _Badge(text: badge!),
                  if (isActive) const _LiveBadge(),
                  // Edit/delete are separate hit targets so the card body
                  // still shows the logo on tap.
                  MouseRegion(
                    cursor: SystemMouseCursors.basic,
                    child: GestureDetector(
                      onTap: onEdit,
                      child: Tooltip(
                        message: 'Edit template',
                        child: Padding(
                          padding: const EdgeInsets.all(2),
                          child: Icon(
                            Icons.edit_outlined,
                            size: 12,
                            color: Colors.white54,
                          ),
                        ),
                      ),
                    ),
                  ),
                  if (onDelete != null)
                    MouseRegion(
                      cursor: SystemMouseCursors.basic,
                      child: GestureDetector(
                        onTap: onDelete,
                        child: Tooltip(
                          message: 'Delete template',
                          child: Padding(
                            padding: const EdgeInsets.all(2),
                            child: Icon(
                              Icons.delete_outline,
                              size: 12,
                              color: colors.roseDanger.withAlpha(200),
                            ),
                          ),
                        ),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 4),
              // Live preview of the template on a dark projector canvas.
              Expanded(
                child: Container(
                  width: double.infinity,
                  decoration: const BoxDecoration(
                    gradient: LinearGradient(
                      colors: [Color(0xFF111827), Color(0xFF030712)],
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                    ),
                    borderRadius: BorderRadius.all(Radius.circular(10)),
                  ),
                  child: Center(
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Padding(
                        padding: const EdgeInsets.all(10),
                        child: preview,
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 6),
              Text(
                description,
                style: GoogleFonts.outfit(
                  fontSize: 9.5,
                  color: noPhoto ? colors.goldPrimary : colors.textSecondary,
                ),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Trailing card that creates a brand-new saved logo template.
class _NewTemplateCard extends StatelessWidget {
  final VoidCallback onTap;

  const _NewTemplateCard({required this.onTap});

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      child: GestureDetector(
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          padding: const EdgeInsets.all(10),
          decoration: BoxDecoration(
            color: colors.surface.withAlpha(context.isDark ? 120 : 180),
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: colors.primary.withAlpha(90), width: 1.0),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withAlpha(90),
                blurRadius: 8,
                offset: const Offset(0, 2),
              ),
            ],
          ),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: colors.primary.withAlpha(30),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: colors.primary.withAlpha(90)),
                ),
                child: Icon(Icons.add, color: colors.primary, size: 22),
              ),
              const SizedBox(height: 10),
              Text(
                'NEW TEMPLATE',
                style: GoogleFonts.outfit(
                  fontWeight: FontWeight.bold,
                  fontSize: 10,
                  letterSpacing: 0.4,
                  color: Colors.white,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                'Save the current logo as a reusable template',
                style: GoogleFonts.outfit(
                  fontSize: 9.5,
                  color: colors.textSecondary,
                ),
                textAlign: TextAlign.center,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _LiveBadge extends StatelessWidget {
  const _LiveBadge();

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        color: const Color(0xFF10B981),
        borderRadius: BorderRadius.circular(4),
      ),
      child: Text(
        'LIVE',
        style: GoogleFonts.outfit(
          fontSize: 8,
          fontWeight: FontWeight.w900,
          color: Colors.black,
        ),
      ),
    );
  }
}

class _Badge extends StatelessWidget {
  final String text;

  const _Badge({required this.text});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        color: Colors.white.withAlpha(26),
        borderRadius: BorderRadius.circular(4),
        border: Border.all(color: Colors.white.withAlpha(40)),
      ),
      child: Text(
        text,
        style: GoogleFonts.outfit(
          fontSize: 8,
          fontWeight: FontWeight.w900,
          color: Colors.white70,
        ),
      ),
    );
  }
}

/// The original media library grid (backgrounds & announcement slides).
class _MediaLibraryGrid extends StatelessWidget {
  final VoidCallback onRefresh;

  const _MediaLibraryGrid({required this.onRefresh});

  @override
  Widget build(BuildContext context) {
    final displaySync = DisplaySyncService.instance;
    final mediaEngine = MediaEngine.instance;
    final colors = context.colors;
    final list = mediaEngine.mediaList;

    return Column(
      children: [
        Row(
          children: [
            Icon(Icons.slideshow, size: 18, color: colors.primary),
            const SizedBox(width: 8),
            Text(
              'Sanctuary Backgrounds & Announcement Slides (${list.length})',
              style: GoogleFonts.outfit(
                fontWeight: FontWeight.bold,
                fontSize: 13,
                color: colors.foreground,
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        Expanded(
          child: GridView.builder(
            gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: 3,
              crossAxisSpacing: 12,
              mainAxisSpacing: 12,
              childAspectRatio: 1.3,
            ),
            itemCount: list.length,
            itemBuilder: (ctx, idx) {
              final media = list[idx];
              final isLive =
                  displaySync.state.contentType == ContentType.media &&
                  displaySync.state.activeMedia?.id == media.id;
              final bgDec = DisplayThemeRenderer.getDecorationForMedia(media);

              return MouseRegion(
                cursor: SystemMouseCursors.click,
                child: GestureDetector(
                  onTap: () => displaySync.setLiveMedia(media),
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 180),
                    padding: const EdgeInsets.all(12),
                    decoration: bgDec.copyWith(
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(
                        color: isLive
                            ? colors.primary
                            : colors.border.withAlpha(context.isDark ? 45 : 25),
                        width: isLive ? 2.0 : 1.0,
                      ),
                      boxShadow: isLive
                          ? [
                              BoxShadow(
                                color: colors.primary.withAlpha(90),
                                blurRadius: 16,
                                offset: const Offset(0, 4),
                              ),
                            ]
                          : [
                              BoxShadow(
                                color: Colors.black.withAlpha(90),
                                blurRadius: 8,
                                offset: const Offset(0, 2),
                              ),
                            ],
                    ),
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(14),
                      clipBehavior: Clip.antiAlias,
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Expanded(
                                child: Text(
                                  media.title,
                                  style: GoogleFonts.outfit(
                                    fontWeight: FontWeight.bold,
                                    fontSize: 12,
                                    color: Colors.white,
                                    shadows: const [
                                      Shadow(
                                        color: Colors.black87,
                                        blurRadius: 4,
                                        offset: Offset(0, 1),
                                      ),
                                    ],
                                  ),
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                              if (isLive)
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 6,
                                    vertical: 2,
                                  ),
                                  decoration: BoxDecoration(
                                    color: const Color(0xFF10B981),
                                    borderRadius: BorderRadius.circular(4),
                                    boxShadow: [
                                      BoxShadow(
                                        color: const Color(
                                          0xFF10B981,
                                        ).withAlpha(120),
                                        blurRadius: 6,
                                      ),
                                    ],
                                  ),
                                  child: Text(
                                    'LIVE',
                                    style: GoogleFonts.outfit(
                                      fontSize: 9,
                                      fontWeight: FontWeight.w900,
                                      color: Colors.black,
                                    ),
                                  ),
                                ),
                            ],
                          ),
                          if (media.titleText != null &&
                              media.titleText!.isNotEmpty)
                            Text(
                              media.titleText!,
                              textAlign: TextAlign.center,
                              style: GoogleFonts.outfit(
                                color: const Color(0xFFFBBF24),
                                fontSize: 12,
                                fontWeight: FontWeight.bold,
                                shadows: const [
                                  Shadow(
                                    color: Colors.black,
                                    blurRadius: 6,
                                    offset: Offset(0, 2),
                                  ),
                                ],
                              ),
                              maxLines: 2,
                            ),
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              GlassButton(
                                label: 'BG Only',
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 8,
                                  vertical: 4,
                                ),
                                fontSize: 10,
                                onPressed: () => displaySync.setBackground(
                                  media.cssBackground ?? '',
                                ),
                              ),
                              GlassIconButton(
                                icon: Icons.edit,
                                size: 26,
                                iconSize: 13,
                                tooltip: 'Edit Slide Text',
                                onPressed: () {
                                  SlideEditorModal.show(
                                    context,
                                    existingSlide: media,
                                    onSlideSaved: onRefresh,
                                  );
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
          ),
        ),
      ],
    );
  }
}
