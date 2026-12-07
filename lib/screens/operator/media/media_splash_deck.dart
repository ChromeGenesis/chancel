import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../models/models.dart';
import '../../../services/display_sync.dart';
import '../../../services/display_theme_renderer.dart';
import '../../../services/splash_templates.dart';
import '../../../services/theme_service.dart';
import '../../../widgets/shared/text_style_cache.dart';
import '../../../widgets/splash/splash_editor_modal.dart';
import '../../../widgets/splash/splash_preview_stage.dart';
import '../../../widgets/shared/schedule_drag_feedback.dart';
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
  final FocusNode _focusNode = FocusNode();

  /// Cards per row. Settled during build from the deck's width (see the
  /// LayoutBuilder below) so arrow-key grid navigation moves by the same row
  /// length the operator can see, instead of a hardcoded 4.
  int _columns = 4;
  int _focusedIndex = 0;

  @override
  void initState() {
    super.initState();
    _displaySync.addListener(_onSyncChanged);
    _store.addListener(_onStoreChanged);
  }

  @override
  void dispose() {
    _displaySync.removeListener(_onSyncChanged);
    _store.removeListener(_onStoreChanged);
    _focusNode.dispose();
    super.dispose();
  }

  // Only the fields this deck actually renders. Sync state ticks at up to
  // 4 Hz (video progress) while this deck sits hidden in an IndexedStack;
  // without this gate every tick rebuilt all splash previews.
  String? _lastSyncSplashId;
  bool _lastSyncSplashLive = false;
  String? _lastSyncFontFamily;

  void _onSyncChanged() {
    if (!mounted) return;
    final state = _displaySync.state;
    final live = _isSplashLive;
    final fontFamily = state.theme.fontFamily;
    if (state.churchSplash.id == _lastSyncSplashId &&
        live == _lastSyncSplashLive &&
        fontFamily == _lastSyncFontFamily) {
      return;
    }
    _lastSyncSplashId = state.churchSplash.id;
    _lastSyncSplashLive = live;
    _lastSyncFontFamily = fontFamily;
    setState(() {});
  }

  void _onStoreChanged() {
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
        if (_displaySync.state.churchSplash.id == edited.id) {
          _displaySync.updateChurchSplash(edited);
        }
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
          style: OutfitStyle.get(fontSize: 12, color: ctx.colors.textSecondary),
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
        await _store.addTemplate(splash);
      },
    );
  }

  KeyEventResult _handleKey(FocusNode node, KeyEvent event) {
    if (event is! KeyDownEvent && event is! KeyRepeatEvent) {
      return KeyEventResult.ignored;
    }
    final templates = _store.templates;
    if (templates.isEmpty) return KeyEventResult.ignored;

    // Ctrl+N → new template
    if (event.logicalKey == LogicalKeyboardKey.keyN &&
        HardwareKeyboard.instance.isControlPressed) {
      _createNewTemplate();
      return KeyEventResult.handled;
    }

    int next = _focusedIndex;
    final key = event.logicalKey;

    if (key == LogicalKeyboardKey.arrowRight) {
      next = (_focusedIndex + 1).clamp(0, templates.length - 1);
    } else if (key == LogicalKeyboardKey.arrowLeft) {
      next = (_focusedIndex - 1).clamp(0, templates.length - 1);
    } else if (key == LogicalKeyboardKey.arrowDown) {
      next = (_focusedIndex + _columns).clamp(0, templates.length - 1);
    } else if (key == LogicalKeyboardKey.arrowUp) {
      next = (_focusedIndex - _columns).clamp(0, templates.length - 1);
    } else if (key == LogicalKeyboardKey.enter ||
        key == LogicalKeyboardKey.space) {
      _apply(templates[_focusedIndex]);
      return KeyEventResult.handled;
    } else {
      return KeyEventResult.ignored;
    }

    if (next != _focusedIndex) {
      setState(() => _focusedIndex = next);
    }
    return KeyEventResult.handled;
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
    // Every card stages its lockup on the backdrop the projector will
    // actually use (theme preset or custom CSS), read from the theme
    // itself — not getBackgroundDecoration(state), whose blackout gate
    // must never darken the gallery while output is blanked.
    final stageDecoration = DisplayThemeRenderer.getThemeDecoration(
      state.theme,
    );

    // Keep focused index in bounds after deletions
    final clampedFocus = _focusedIndex.clamp(
      0,
      (templates.length - 1).clamp(0, templates.length),
    );

    return GestureDetector(
      onTap: _focusNode.requestFocus,
      child: Focus(
        focusNode: _focusNode,
        onKeyEvent: _handleKey,
        child: LayoutBuilder(
          builder: (context, constraints) {
            // Each card has to hold a legible preview, so the grid gives up
            // columns rather than shrinking them: four on a wide deck, fewer
            // as it narrows.
            _columns = (constraints.maxWidth / 240).floor().clamp(2, 4);

            return GridView.builder(
              padding: const EdgeInsets.only(bottom: 72),
              gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: _columns,
                crossAxisSpacing: 10,
                mainAxisSpacing: 10,
                // Matches the sibling decks (alerts/countdowns/photos 1.45,
                // videos 1.48): 1.18 made splash cards ~25% taller than
                // everything else in the Service Deck.
                childAspectRatio: 1.45,
              ),
              itemCount: templates.length,
              itemBuilder: (ctx, idx) {
                final tpl = templates[idx];
                final isSelected = state.churchSplash.id == tpl.id;
                final isBuiltIn = tpl.id.startsWith('tpl-');
                final isFocused = _focusNode.hasFocus && idx == clampedFocus;
                final style = splashTemplateById(tpl.template);
                final card = SplashTemplateCard(
                  // Built-ins all carry the same saved church name, so
                  // titling their cards with it made the footer repeat the
                  // preview five times. A built-in's identity is its
                  // layout: title it with the style, and let the subtitle
                  // carry the catalogue description. A custom template's
                  // saved name is the distinguishing field, so it stays.
                  title: isBuiltIn
                      ? style.label
                      : (tpl.name.isNotEmpty ? tpl.name : style.label),
                  subtitle: isBuiltIn
                      ? 'Built-in preset'
                      : '${style.label} · Custom',
                  isSelected: isSelected,
                  isLive: isSelected && isSplashLive,
                  isFocused: isFocused,
                  preview: SplashPreviewStage(
                    logo: tpl,
                    fontFamily: state.theme.fontFamily,
                    nameFontSize: 24,
                    taglineFontSize: 9,
                    emblemSize: 48,
                    decoration: stageDecoration,
                    padding: 10,
                  ),
                  onTap: () {
                    _focusNode.requestFocus();
                    setState(() => _focusedIndex = idx);
                    _apply(tpl);
                  },
                  onEdit: () => _edit(tpl),
                  onDelete: isBuiltIn ? null : () => _delete(tpl),
                );

                return Draggable<ChurchSplashInfo>(
                  data: tpl,
                  dragAnchorStrategy: ScheduleDragFeedback.anchorBelowPointer,
                  feedback: ScheduleDragFeedback(
                    icon: Icons.flare_outlined,
                    title: tpl.name.isNotEmpty ? tpl.name : 'Church Splash',
                    color: const Color(0xFFF97316),
                  ),
                  childWhenDragging: Opacity(opacity: 0.4, child: card),
                  child: card,
                );
              },
            );
          },
        ),
      ),
    );
  }
}

typedef MediaLogoDeck = MediaSplashDeck;
