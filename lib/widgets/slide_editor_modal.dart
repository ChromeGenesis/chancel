import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import '../models/models.dart';
import '../services/display_theme_renderer.dart';
import '../services/media_engine.dart';
import '../services/theme_service.dart';
import 'glass_widgets.dart';

class SlideEditorModal extends StatefulWidget {
  final MediaItem? existingSlide;
  final VoidCallback onSlideSaved;

  const SlideEditorModal({
    super.key,
    this.existingSlide,
    required this.onSlideSaved,
  });

  static Future<void> show(
    BuildContext context, {
    MediaItem? existingSlide,
    required VoidCallback onSlideSaved,
  }) {
    return showDialog(
      context: context,
      barrierColor: Colors.black.withAlpha(180),
      builder: (ctx) => SlideEditorModal(
        existingSlide: existingSlide,
        onSlideSaved: onSlideSaved,
      ),
    );
  }

  @override
  State<SlideEditorModal> createState() => _SlideEditorModalState();
}

class _SlideEditorModalState extends State<SlideEditorModal> {
  late final TextEditingController _titleController;
  late final TextEditingController _titleTextController;
  late final TextEditingController _subtitleTextController;
  late String _selectedCategory;
  late String _selectedBackground;

  final List<Map<String, String>> _backgroundPresets = [
    {
      'id': 'vantablack',
      'name': 'Vantablack OLED',
      'css': 'radial-gradient(circle at 50% 30%, #111111 0%, #000000 100%)',
    },
    {
      'id': 'midnight-gold',
      'name': 'Midnight Gold',
      'css':
          'radial-gradient(circle at 50% 30%, rgba(217, 119, 6, 0.35), transparent 70%), linear-gradient(135deg, #020617 0%, #0f172a 50%, #1e1b4b 100%)',
    },
    {
      'id': 'deep-sanctuary',
      'name': 'Midnight Sky',
      'css':
          'radial-gradient(ellipse at top, rgba(56, 189, 248, 0.25), transparent 60%), linear-gradient(180deg, #030712 0%, #082f49 70%, #020617 100%)',
    },
    {
      'id': 'emerald-grace',
      'name': 'Emerald Living',
      'css':
          'radial-gradient(circle at top right, rgba(16, 185, 129, 0.25), transparent 60%), linear-gradient(135deg, #022c22 0%, #064e3b 50%, #020617 100%)',
    },
    {
      'id': 'royal-burgundy',
      'name': 'Royal Glory',
      'css':
          'radial-gradient(circle at 50% 20%, rgba(225, 29, 72, 0.25), transparent 70%), linear-gradient(135deg, #4c0519 0%, #1f040d 60%, #020617 100%)',
    },
    {
      'id': 'dark-slate',
      'name': 'Dark Slate Minimal',
      'css': 'linear-gradient(135deg, #0f172a 0%, #1e293b 60%, #020617 100%)',
    },
  ];

  @override
  void initState() {
    super.initState();
    final slide = widget.existingSlide;
    _titleController = TextEditingController(text: slide?.title ?? '');
    _titleTextController = TextEditingController(text: slide?.titleText ?? '');
    _subtitleTextController = TextEditingController(
      text: slide?.subtitleText ?? '',
    );
    _selectedCategory = slide?.category ?? 'Announcement';
    _selectedBackground =
        slide?.cssBackground ?? _backgroundPresets.first['css']!;
  }

  @override
  void dispose() {
    _titleController.dispose();
    _titleTextController.dispose();
    _subtitleTextController.dispose();
    super.dispose();
  }

  void _handleSave() {
    final title = _titleController.text.trim().isEmpty
        ? 'Announcement Slide'
        : _titleController.text.trim();
    final titleText = _titleTextController.text.trim();
    final subtitleText = _subtitleTextController.text.trim();

    if (widget.existingSlide != null) {
      final updated = MediaItem(
        id: widget.existingSlide!.id,
        title: title,
        category: _selectedCategory,
        type: 'slide',
        titleText: titleText,
        subtitleText: subtitleText,
        cssBackground: _selectedBackground,
        thumb: widget.existingSlide!.thumb,
      );
      MediaEngine.instance.updateMedia(widget.existingSlide!.id, updated);
    } else {
      MediaEngine.instance.addCustomSlide(
        title: title,
        category: _selectedCategory,
        titleText: titleText,
        subtitleText: subtitleText,
        cssBackground: _selectedBackground,
      );
    }

    widget.onSlideSaved();
    GlassSnackbar.show(
      context,
      type: SnackType.success,
      title: widget.existingSlide != null ? 'Slide Updated' : 'Slide Created',
      message: '"$title" saved to your media library.',
    );
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final isDark = context.isDark;

    return Center(
      child: Material(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(20),
        clipBehavior: Clip.antiAlias,
        child: ClipRRect(
          borderRadius: BorderRadius.circular(20),
          clipBehavior: Clip.antiAlias,
          child: Container(
            width: 580,
            constraints: const BoxConstraints(maxHeight: 720),
            padding: const EdgeInsets.all(22),
            decoration: BoxDecoration(
              color: colors.surface.withAlpha(240),
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: colors.borderGlass, width: 1.0),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withAlpha(100),
                  blurRadius: 32,
                  offset: const Offset(0, 12),
                ),
              ],
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Header
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Row(
                      children: [
                        Container(
                          width: 36,
                          height: 36,
                          decoration: BoxDecoration(
                            color: colors.goldPrimary.withAlpha(40),
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(
                              color: colors.goldPrimary.withAlpha(90),
                            ),
                          ),
                          child: Icon(
                            Icons.slideshow,
                            color: colors.goldPrimary,
                            size: 20,
                          ),
                        ),
                        const SizedBox(width: 12),
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              widget.existingSlide != null
                                  ? 'Edit Announcement Slide'
                                  : 'Create Custom Text Slide',
                              style: GoogleFonts.outfit(
                                fontSize: 16,
                                fontWeight: FontWeight.bold,
                                color: isDark
                                    ? Colors.white
                                    : const Color(0xFF0F172A),
                              ),
                            ),
                            Text(
                              'Design live sermon notes, tithes, or announcement slides',
                              style: GoogleFonts.outfit(
                                fontSize: 11,
                                color: isDark
                                    ? Colors.white60
                                    : const Color(0xFF64748B),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                    GlassIconButton(
                      icon: Icons.close,
                      size: 30,
                      iconSize: 16,
                      onPressed: () => Navigator.of(context).pop(),
                    ),
                  ],
                ),
                const SizedBox(height: 16),

                // Fields & Preview
                Expanded(
                  child: SingleChildScrollView(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        // Live Preview Box with Dynamic Gradient
                        Container(
                          height: 110,
                          width: double.infinity,
                          decoration:
                              DisplayThemeRenderer.getDecorationFromCss(
                                _selectedBackground,
                              ).copyWith(
                                borderRadius: BorderRadius.circular(12),
                                border: Border.all(
                                  color: colors.goldPrimary.withAlpha(150),
                                  width: 1.5,
                                ),
                                boxShadow: [
                                  BoxShadow(
                                    color: Colors.black.withAlpha(100),
                                    blurRadius: 12,
                                    offset: const Offset(0, 4),
                                  ),
                                ],
                              ),
                          child: Center(
                            child: Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 16,
                              ),
                              child: Column(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Text(
                                    _titleTextController.text.isEmpty
                                        ? 'MAIN SLIDE HEADLINE'
                                        : _titleTextController.text,
                                    style: GoogleFonts.outfit(
                                      fontSize: 14,
                                      fontWeight: FontWeight.bold,
                                      color: const Color(0xFFFBBF24),
                                    ),
                                    textAlign: TextAlign.center,
                                    maxLines: 2,
                                  ),
                                  if (_subtitleTextController
                                      .text
                                      .isNotEmpty) ...[
                                    const SizedBox(height: 4),
                                    Text(
                                      _subtitleTextController.text,
                                      style: GoogleFonts.outfit(
                                        fontSize: 11,
                                        color: Colors.white,
                                      ),
                                      textAlign: TextAlign.center,
                                      maxLines: 2,
                                    ),
                                  ],
                                ],
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(height: 14),

                        // Slide Name & Category
                        Row(
                          children: [
                            Expanded(
                              flex: 3,
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    'Slide Name (Internal Library)',
                                    style: GoogleFonts.outfit(
                                      fontSize: 11,
                                      fontWeight: FontWeight.w600,
                                      color: isDark
                                          ? Colors.white70
                                          : const Color(0xFF475569),
                                    ),
                                  ),
                                  const SizedBox(height: 4),
                                  TextField(
                                    controller: _titleController,
                                    style: GoogleFonts.outfit(
                                      fontSize: 12,
                                      color: isDark
                                          ? Colors.white
                                          : const Color(0xFF0F172A),
                                    ),
                                    decoration: glassInputDecoration(
                                      context: context,
                                      hintText: 'e.g. Welcome & Announcements',
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              flex: 2,
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    'Category',
                                    style: GoogleFonts.outfit(
                                      fontSize: 11,
                                      fontWeight: FontWeight.w600,
                                      color: isDark
                                          ? Colors.white70
                                          : const Color(0xFF475569),
                                    ),
                                  ),
                                  const SizedBox(height: 4),
                                  GlassSelect<String>(
                                    value: _selectedCategory,
                                    items: const [
                                      GlassSelectItem(
                                        value: 'Announcement',
                                        label: 'Announcement',
                                      ),
                                      GlassSelectItem(
                                        value: 'Sermon',
                                        label: 'Sermon Note',
                                      ),
                                      GlassSelectItem(
                                        value: 'Giving',
                                        label: 'Tithes & Offering',
                                      ),
                                      GlassSelectItem(
                                        value: 'Background',
                                        label: 'Background',
                                      ),
                                    ],
                                    onChanged: (v) {
                                      if (v != null) {
                                        setState(() => _selectedCategory = v);
                                      }
                                    },
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 12),

                        // Main Headline
                        Text(
                          'Main Slide Headline / Title',
                          style: GoogleFonts.outfit(
                            fontSize: 11,
                            fontWeight: FontWeight.w600,
                            color: isDark
                                ? Colors.white70
                                : const Color(0xFF475569),
                          ),
                        ),
                        const SizedBox(height: 4),
                        TextField(
                          controller: _titleTextController,
                          onChanged: (_) => setState(() {}),
                          style: GoogleFonts.outfit(
                            fontSize: 13,
                            fontWeight: FontWeight.bold,
                            color: isDark
                                ? Colors.white
                                : const Color(0xFF0F172A),
                          ),
                          decoration: glassInputDecoration(
                            context: context,
                            hintText: 'e.g. WELCOME TO RHEMA WORSHIP',
                          ),
                        ),
                        const SizedBox(height: 12),

                        // Subtitle / Body text
                        Text(
                          'Subtitle / Body Text',
                          style: GoogleFonts.outfit(
                            fontSize: 11,
                            fontWeight: FontWeight.w600,
                            color: isDark
                                ? Colors.white70
                                : const Color(0xFF475569),
                          ),
                        ),
                        const SizedBox(height: 4),
                        TextField(
                          controller: _subtitleTextController,
                          onChanged: (_) => setState(() {}),
                          maxLines: 3,
                          style: GoogleFonts.outfit(
                            fontSize: 12,
                            color: isDark
                                ? Colors.white
                                : const Color(0xFF0F172A),
                          ),
                          decoration: glassInputDecoration(
                            context: context,
                            hintText:
                                'e.g. We are blessed to have you worship with us today!',
                          ),
                        ),
                        const SizedBox(height: 14),

                        // Background Theme Preset
                        Text(
                          'Background Theme Preset',
                          style: GoogleFonts.outfit(
                            fontSize: 11,
                            fontWeight: FontWeight.w600,
                            color: isDark
                                ? Colors.white70
                                : const Color(0xFF475569),
                          ),
                        ),
                        const SizedBox(height: 6),
                        Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: _backgroundPresets.map((bg) {
                            final isSelected = _selectedBackground == bg['css'];
                            return GlassChip(
                              label: bg['name']!,
                              isSelected: isSelected,
                              onTap: () => setState(
                                () => _selectedBackground = bg['css']!,
                              ),
                            );
                          }).toList(),
                        ),
                      ],
                    ),
                  ),
                ),

                const SizedBox(height: 16),
                // Footer
                Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    GlassButton(
                      label: 'Cancel',
                      onPressed: () => Navigator.of(context).pop(),
                    ),
                    const SizedBox(width: 8),
                    GlassButton(
                      label: 'Save Slide',
                      isPrimary: true,
                      icon: const Icon(Icons.check, size: 14),
                      onPressed: _handleSave,
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
