import 'dart:io';

import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import '../models/models.dart';
import '../services/logo_photo_picker.dart';
import '../services/logo_templates.dart';
import '../services/theme_service.dart';
import 'church_logo_view.dart';
import 'glass_widgets.dart';

/// Single source of truth for editing the church logo (name, tagline,
/// template style, photo). Used by Settings and by the Logo Templates deck in
/// the Media workspace — built-in template cards, custom templates, and the
/// "new template" action all open this editor.
class LogoEditorModal extends StatefulWidget {
  /// The config to start from.
  final ChurchLogoInfo initialLogo;

  /// Header copy: 'Edit Logo' / 'New Logo Template' / custom-template name.
  final String title;

  /// Invoked with the edited config when the user hits Save.
  final ValueChanged<ChurchLogoInfo> onSave;

  const LogoEditorModal({
    super.key,
    required this.initialLogo,
    required this.title,
    required this.onSave,
  });

  static Future<void> show(
    BuildContext context, {
    required ChurchLogoInfo initialLogo,
    required String title,
    required ValueChanged<ChurchLogoInfo> onSave,
  }) {
    return showDialog(
      context: context,
      barrierColor: Colors.black.withAlpha(180),
      builder: (ctx) => LogoEditorModal(
        initialLogo: initialLogo,
        title: title,
        onSave: onSave,
      ),
    );
  }

  @override
  State<LogoEditorModal> createState() => _LogoEditorModalState();
}

class _LogoEditorModalState extends State<LogoEditorModal> {
  late final TextEditingController _nameController;
  late final TextEditingController _taglineController;
  late final TextEditingController _monogramController;
  late String _template;
  late String _imagePath;

  @override
  void initState() {
    super.initState();
    _nameController = TextEditingController(text: widget.initialLogo.name);
    _taglineController = TextEditingController(
      text: widget.initialLogo.tagline,
    );
    _monogramController = TextEditingController(
      text: widget.initialLogo.monogram,
    );
    _template = widget.initialLogo.template;
    _imagePath = widget.initialLogo.imagePath;
  }

  @override
  void dispose() {
    _nameController.dispose();
    _taglineController.dispose();
    _monogramController.dispose();
    super.dispose();
  }

  ChurchLogoInfo get _draft => ChurchLogoInfo(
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
    // Preserve the id when editing a saved custom template; new drafts get a
    // fresh id when the store saves them.
    id: widget.initialLogo.id,
  );

  void _handleSave() {
    widget.onSave(_draft);
    GlassSnackbar.show(
      context,
      type: SnackType.success,
      title: 'Logo Saved',
      message: 'Church logo configuration updated.',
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
            width: 560,
            padding: const EdgeInsets.all(22),
            decoration: BoxDecoration(
              color: colors.surface.withAlpha(245),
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
                            Icons.church,
                            color: colors.goldPrimary,
                            size: 20,
                          ),
                        ),
                        const SizedBox(width: 12),
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              widget.title,
                              style: GoogleFonts.outfit(
                                fontSize: 16,
                                fontWeight: FontWeight.bold,
                                color: isDark
                                    ? Colors.white
                                    : const Color(0xFF0F172A),
                              ),
                            ),
                            Text(
                              'Name, tagline, template style & photo',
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

                // Live preview + fields
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      width: 190,
                      height: 118,
                      decoration: BoxDecoration(
                        gradient: const LinearGradient(
                          colors: [Color(0xFF111827), Color(0xFF030712)],
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                        ),
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: Colors.white.withAlpha(16)),
                      ),
                      child: Center(
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Padding(
                            padding: const EdgeInsets.all(12),
                            child: ChurchLogoView(
                              logo: _draft,
                              fontFamily: 'segoe',
                              nameFontSize: 18,
                              taglineFontSize: 7.5,
                              emblemSize: 34,
                            ),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          TextField(
                            controller: _nameController,
                            style: GoogleFonts.outfit(
                              fontSize: 12,
                              color: isDark
                                  ? Colors.white
                                  : const Color(0xFF0F172A),
                            ),
                            onChanged: (_) => setState(() {}),
                            decoration: glassInputDecoration(
                              context: context,
                              hintText: 'Church Name',
                              prefixIcon: Icon(
                                Icons.badge_outlined,
                                size: 16,
                                color: colors.goldPrimary,
                              ),
                            ),
                          ),
                          const SizedBox(height: 8),
                          TextField(
                            controller: _taglineController,
                            style: GoogleFonts.outfit(
                              fontSize: 12,
                              color: isDark
                                  ? Colors.white
                                  : const Color(0xFF0F172A),
                            ),
                            onChanged: (_) => setState(() {}),
                            decoration: glassInputDecoration(
                              context: context,
                              hintText: 'Tagline (e.g. Living Word of God)',
                              prefixIcon: Icon(
                                Icons.format_quote,
                                size: 16,
                                color: colors.goldPrimary,
                              ),
                            ),
                          ),
                          const SizedBox(height: 8),
                          TextField(
                            controller: _monogramController,
                            maxLength: 1,
                            onChanged: (_) => setState(() {}),
                            style: GoogleFonts.outfit(
                              fontSize: 12,
                              fontWeight: FontWeight.bold,
                              color: isDark
                                  ? Colors.white
                                  : const Color(0xFF0F172A),
                            ),
                            decoration: glassInputDecoration(
                              context: context,
                              hintText: 'Emblem letter (e.g. R)',
                              prefixIcon: Icon(
                                Icons.text_fields,
                                size: 16,
                                color: colors.goldPrimary,
                              ),
                            ).copyWith(counterText: ''),
                          ),
                          const SizedBox(height: 10),
                          Wrap(
                            spacing: 6,
                            runSpacing: 6,
                            children: kLogoTemplates.map((t) {
                              return GlassChip(
                                label: t.label,
                                isSelected: _template == t.id,
                                onTap: () => setState(() => _template = t.id),
                              );
                            }).toList(),
                          ),
                          const SizedBox(height: 10),
                          Row(
                            children: [
                              GlassButton(
                                icon: const Icon(
                                  Icons.photo_library_outlined,
                                  size: 14,
                                ),
                                label: 'Choose Photo…',
                                isPrimary: true,
                                onPressed: () async {
                                  final path = await pickAndStoreLogoPhoto();
                                  if (path != null) {
                                    setState(() => _imagePath = path);
                                    if (context.mounted) {
                                      GlassSnackbar.show(
                                        context,
                                        type: SnackType.info,
                                        title: 'Photo Selected',
                                        message: 'Emblem image attached.',
                                      );
                                    }
                                  }
                                },
                              ),
                              if (_imagePath.isNotEmpty) ...[
                                const SizedBox(width: 8),
                                Expanded(
                                  child: Text(
                                    '✓ ${_imagePath.split(Platform.pathSeparator).last}',
                                    style: GoogleFonts.outfit(
                                      fontSize: 10,
                                      color: colors.emeraldLive,
                                    ),
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                                GlassButton(
                                  label: 'Remove',
                                  isDanger: true,
                                  onPressed: () =>
                                      setState(() => _imagePath = ''),
                                ),
                              ],
                            ],
                          ),
                        ],
                      ),
                    ),
                  ],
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
                      label: 'Save Logo',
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
