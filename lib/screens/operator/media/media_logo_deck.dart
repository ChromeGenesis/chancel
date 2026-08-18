import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../../models/models.dart';
import '../../../services/display_sync.dart';
import '../../../services/logo_templates.dart';
import '../../../services/theme_service.dart';
import '../../../widgets/church_logo_view.dart';
import '../../../widgets/logo_editor_modal.dart';

class MediaLogoDeck extends StatefulWidget {
  const MediaLogoDeck({super.key});

  @override
  State<MediaLogoDeck> createState() => _MediaLogoDeckState();
}

class _MediaLogoDeckState extends State<MediaLogoDeck> {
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
    if (_displaySync.state.churchLogo.id == logo.id) {
      final next = _store.templates.isNotEmpty ? _store.templates.first : null;
      if (next != null) _apply(next);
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
        crossAxisCount: 4,
        crossAxisSpacing: 10,
        mainAxisSpacing: 10,
        childAspectRatio: 1.0,
      ),
      itemCount: templates.length + 1,
      itemBuilder: (ctx, idx) {
        if (idx < templates.length) {
          final tpl = templates[idx];
          final style = logoTemplateById(tpl.template);
          final isSelected = state.churchLogo.id == tpl.id;
          final isBuiltIn = tpl.id.startsWith('tpl-');
          final noPhoto = tpl.template == 'photo' && !tpl.hasPhoto;
          final blankWithPhoto = tpl.template == 'blank' && tpl.hasPhoto;
          return _TemplateCard(
            label: isBuiltIn ? style.label : tpl.name,
            icon: style.icon,
            description: noPhoto
                ? 'No photo'
                : blankWithPhoto
                ? 'Photo, no text'
                : style.description,
            noPhoto: noPhoto,
            isSelected: isSelected,
            isLive: isSelected && isLogoLive,
            badge: isBuiltIn ? null : 'CUSTOM',
            preview: ChurchLogoView(
              logo: tpl,
              fontFamily: state.theme.fontFamily,
              nameFontSize: 14,
              taglineFontSize: 5.5,
              emblemSize: 26,
            ),
            onTap: () => _apply(tpl),
            onEdit: () => _edit(tpl),
            onDelete: isBuiltIn ? null : () => _delete(tpl),
          );
        }

        return _NewTemplateCard(onTap: _createNewTemplate);
      },
    );
  }
}

class _TemplateCard extends StatefulWidget {
  final String label;
  final IconData icon;
  final String description;
  final bool noPhoto;
  final bool isSelected;
  final bool isLive;
  final Widget preview;
  final VoidCallback onTap;
  final VoidCallback onEdit;
  final VoidCallback? onDelete;
  final String? badge;

  const _TemplateCard({
    required this.label,
    required this.icon,
    required this.description,
    required this.isSelected,
    required this.isLive,
    required this.preview,
    required this.onTap,
    required this.onEdit,
    this.onDelete,
    this.noPhoto = false,
    this.badge,
  });

  @override
  State<_TemplateCard> createState() => _TemplateCardState();
}

class _TemplateCardState extends State<_TemplateCard> {
  bool _isHovered = false;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final isLive = widget.isLive;
    final isSelected = widget.isSelected;

    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _isHovered = true),
      onExit: (_) => setState(() => _isHovered = false),
      child: GestureDetector(
        onTap: widget.onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          padding: const EdgeInsets.all(8),
          decoration: BoxDecoration(
            color: colors.surface.withAlpha(context.isDark ? 120 : 180),
            borderRadius: BorderRadius.circular(10),
            border: Border.all(
              color: isLive
                  ? colors.live
                  : isSelected
                  ? colors.goldPrimary
                  : _isHovered
                  ? colors.border.withAlpha(context.isDark ? 80 : 50)
                  : colors.border.withAlpha(context.isDark ? 30 : 20),
              width: (isLive || isSelected) ? 1.5 : 1.0,
            ),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withAlpha((isLive || isSelected) ? 140 : 80),
                blurRadius: (isLive || isSelected) ? 10 : 6,
                offset: const Offset(0, 2),
              ),
            ],
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Header row: icon, label, badges
              Row(
                children: [
                  Icon(widget.icon, size: 12, color: colors.goldPrimary),
                  const SizedBox(width: 4),
                  Expanded(
                    child: Text(
                      widget.label.toUpperCase(),
                      style: GoogleFonts.outfit(
                        fontWeight: FontWeight.bold,
                        fontSize: 9,
                        letterSpacing: 0.3,
                        color: Colors.white,
                      ),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  if (widget.badge != null) _Badge(text: widget.badge!),
                  if (isLive)
                    const _LiveBadge()
                  else if (isSelected)
                    const _ActiveBadge(),
                ],
              ),
              const SizedBox(height: 4),
              // Preview
              Expanded(
                child: Container(
                  width: double.infinity,
                  decoration: const BoxDecoration(
                    gradient: LinearGradient(
                      colors: [Color(0xFF111827), Color(0xFF030712)],
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                    ),
                    borderRadius: BorderRadius.all(Radius.circular(8)),
                  ),
                  child: Center(
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Padding(
                        padding: const EdgeInsets.all(8),
                        child: widget.preview,
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 4),
              // Bottom row: concise description + action buttons
              Row(
                children: [
                  Expanded(
                    child: Text(
                      widget.description,
                      style: GoogleFonts.outfit(
                        fontSize: 9.5,
                        fontWeight: FontWeight.w500,
                        color: widget.noPhoto
                            ? colors.goldPrimary
                            : colors.textSecondary,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  if (widget.onDelete != null && _isHovered) ...[
                    GestureDetector(
                      onTap: widget.onDelete,
                      child: Container(
                        width: 20,
                        height: 20,
                        decoration: BoxDecoration(
                          color: colors.roseDanger.withAlpha(30),
                          shape: BoxShape.circle,
                        ),
                        child: Icon(
                          Icons.delete_outline,
                          size: 11,
                          color: colors.roseDanger,
                        ),
                      ),
                    ),
                    const SizedBox(width: 4),
                  ],
                  GestureDetector(
                    onTap: widget.onEdit,
                    child: Container(
                      width: 20,
                      height: 20,
                      decoration: BoxDecoration(
                        color: _isHovered
                            ? colors.primary.withAlpha(60)
                            : colors.primary.withAlpha(25),
                        shape: BoxShape.circle,
                        border: Border.all(
                          color: _isHovered
                              ? colors.primary
                              : colors.primary.withAlpha(80),
                          width: 0.8,
                        ),
                      ),
                      child: Icon(
                        Icons.edit,
                        size: 11.5,
                        color: colors.primary,
                      ),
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

class _NewTemplateCard extends StatefulWidget {
  final VoidCallback onTap;

  const _NewTemplateCard({required this.onTap});

  @override
  State<_NewTemplateCard> createState() => _NewTemplateCardState();
}

class _NewTemplateCardState extends State<_NewTemplateCard> {
  bool _isHovered = false;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _isHovered = true),
      onExit: (_) => setState(() => _isHovered = false),
      child: GestureDetector(
        onTap: widget.onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          padding: const EdgeInsets.all(8),
          decoration: BoxDecoration(
            color: colors.surface.withAlpha(context.isDark ? 120 : 180),
            borderRadius: BorderRadius.circular(10),
            border: Border.all(
              color: _isHovered
                  ? colors.border.withAlpha(context.isDark ? 80 : 50)
                  : colors.border.withAlpha(context.isDark ? 30 : 20),
              width: 1.0,
            ),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withAlpha(_isHovered ? 110 : 80),
                blurRadius: _isHovered ? 8 : 6,
                offset: const Offset(0, 2),
              ),
            ],
          ),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Container(
                width: 32,
                height: 32,
                decoration: BoxDecoration(
                  color: colors.primary.withAlpha(_isHovered ? 45 : 30),
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(
                    color: colors.primary.withAlpha(_isHovered ? 130 : 90),
                  ),
                ),
                child: Icon(Icons.add, color: colors.primary, size: 18),
              ),
              const SizedBox(height: 8),
              Text(
                'NEW',
                style: GoogleFonts.outfit(
                  fontWeight: FontWeight.bold,
                  fontSize: 9,
                  letterSpacing: 0.4,
                  color: Colors.white,
                ),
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
    final colors = context.colors;
    return Container(
      margin: const EdgeInsets.only(left: 4),
      padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
      decoration: BoxDecoration(
        color: colors.live,
        borderRadius: BorderRadius.circular(3),
      ),
      child: Text(
        'LIVE',
        style: GoogleFonts.outfit(
          fontSize: 7,
          fontWeight: FontWeight.w900,
          color: Colors.black,
        ),
      ),
    );
  }
}

class _ActiveBadge extends StatelessWidget {
  const _ActiveBadge();

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Container(
      margin: const EdgeInsets.only(left: 4),
      padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
      decoration: BoxDecoration(
        color: colors.goldPrimary.withAlpha(50),
        borderRadius: BorderRadius.circular(3),
        border: Border.all(color: colors.goldPrimary.withAlpha(160), width: 0.8),
      ),
      child: Text(
        'ARMED',
        style: GoogleFonts.outfit(
          fontSize: 7,
          fontWeight: FontWeight.w900,
          color: colors.textGold,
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
      margin: const EdgeInsets.only(left: 4),
      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 1),
      decoration: BoxDecoration(
        color: Colors.white.withAlpha(26),
        borderRadius: BorderRadius.circular(3),
        border: Border.all(color: Colors.white.withAlpha(40)),
      ),
      child: Text(
        text,
        style: GoogleFonts.outfit(
          fontSize: 7,
          fontWeight: FontWeight.w900,
          color: Colors.white70,
        ),
      ),
    );
  }
}
