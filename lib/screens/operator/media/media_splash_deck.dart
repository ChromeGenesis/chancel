import 'package:flutter/material.dart';
import '../../../widgets/shared/text_style_cache.dart';

import '../../../models/models.dart';
import '../../../services/display_sync.dart';
import '../../../services/splash_templates.dart';
import '../../../services/theme_service.dart';
import '../../../widgets/church_splash_view.dart';
import '../../../widgets/splash_editor_modal.dart';
import 'splash_template_card.dart';

/// Presentation deck for browsing, applying, editing and creating church splash templates.
class MediaSplashDeck extends StatefulWidget {
  const MediaSplashDeck({super.key});

  @override
  State<MediaSplashDeck> createState() => _MediaSplashDeckState();
}

class _MediaSplashDeckState extends State<MediaSplashDeck> {
  final DisplaySyncService _displaySync = DisplaySyncService.instance;
  final SplashTemplateStore _store = SplashTemplateStore.instance;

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

  bool get _isSplashLive {
    final state = _displaySync.state;
    return state.isLive &&
        state.contentType == ContentType.splash &&
        !state.isBlack &&
        !state.isClear;
  }

  void _apply(ChurchSplashInfo splash) {
    _displaySync.updateChurchSplash(splash);
    _displaySync.showSplash();
  }

  Future<void> _edit(ChurchSplashInfo splash) async {
    final isBuiltIn = splash.id.startsWith('tpl-');
    final style = splashTemplateById(splash.template);
    await SplashEditorModal.show(
      context,
      initialSplash: splash,
      title: isBuiltIn ? 'Edit ${style.label}' : 'Edit ${splash.name}',
      onSave: (edited) async {
        await _store.updateTemplate(edited);
        _apply(edited);
      },
    );
  }

  Future<void> _delete(ChurchSplashInfo splash) async {
    final confirmed = await showDialog<bool>(
      context: context,
      barrierColor: Colors.black.withAlpha(180),
      builder: (ctx) => AlertDialog(
        backgroundColor: ctx.colors.surface,
        title: Text(
          'Delete "${splash.name}"?',
          style: OutfitStyle.get(fontSize: 15, color: ctx.colors.foreground),
        ),
        content: Text(
          'This saved splash template will be removed. This cannot be undone.',
          style: OutfitStyle.get(
            fontSize: 12,
            color: ctx.colors.textSecondary,
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: Text('Cancel', style: OutfitStyle.get(fontSize: 12)),
          ),
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: Text(
              'Delete',
              style: OutfitStyle.get(
                fontSize: 12,
                color: ctx.colors.roseDanger,
              ),
            ),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    await _store.deleteTemplate(splash.id);
    if (_displaySync.state.churchSplash.id == splash.id) {
      final next = _store.templates.isNotEmpty ? _store.templates.first : null;
      if (next != null) _apply(next);
    }
  }

  Future<void> _createNewTemplate() async {
    final active =
        _store.byId(_displaySync.state.churchSplash.id) ??
        (_store.templates.isNotEmpty ? _store.templates.first : null);
    await SplashEditorModal.show(
      context,
      initialSplash: active ?? ChurchSplashInfo(),
      title: 'New Splash Template',
      onSave: (splash) async {
        final saved = await _store.addTemplate(splash);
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
    final isSplashLive = _isSplashLive;

    return GridView.builder(
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 4,
        crossAxisSpacing: 10,
        mainAxisSpacing: 10,
        childAspectRatio: 1.38,
      ),
      itemCount: templates.length + 1,
      itemBuilder: (ctx, idx) {
        if (idx < templates.length) {
          final tpl = templates[idx];
          final isSelected = state.churchSplash.id == tpl.id;
          final isBuiltIn = tpl.id.startsWith('tpl-');
          return SplashTemplateCard(
            isSelected: isSelected,
            isLive: isSelected && isSplashLive,
            preview: ChurchSplashView(
              logo: tpl,
              fontFamily: state.theme.fontFamily,
              nameFontSize: 14.5,
              taglineFontSize: 6.0,
              emblemSize: 30,
            ),
            onTap: () => _apply(tpl),
            onEdit: () => _edit(tpl),
            onDelete: isBuiltIn ? null : () => _delete(tpl),
          );
        }

        return NewSplashTemplateCard(onTap: _createNewTemplate);
      },
    );
  }
}

typedef MediaLogoDeck = MediaSplashDeck;
