import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../../models/models.dart';
import '../../../services/display_sync.dart';
import '../../../services/logo_templates.dart';
import '../../../services/theme_service.dart';
import '../../../widgets/church_logo_view.dart';
import '../../../widgets/logo_editor_modal.dart';
import 'logo_template_card.dart';

/// Presentation deck for browsing, applying, editing and creating church logo templates.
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
          style: GoogleFonts.outfit(
            fontSize: 15,
            color: ctx.colors.foreground,
          ),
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
          return LogoTemplateCard(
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

        return NewLogoTemplateCard(onTap: _createNewTemplate);
      },
    );
  }
}
