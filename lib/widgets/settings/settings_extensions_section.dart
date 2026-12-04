import 'package:flutter/material.dart';
import 'package:file_selector/file_selector.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../services/extension_service.dart';
import '../../services/settings_service.dart';
import '../../services/theme_service.dart';
import '../glass_widgets.dart';
import 'settings_scroll_column.dart';

/// Install and manage user-supplied extension packages and registries.
class SettingsExtensionsSection extends StatefulWidget {
  const SettingsExtensionsSection({super.key});

  @override
  State<SettingsExtensionsSection> createState() =>
      _SettingsExtensionsSectionState();
}

class _SettingsExtensionsSectionState extends State<SettingsExtensionsSection> {
  final _linkController = TextEditingController();
  final _registryController = TextEditingController();
  final _supportController = TextEditingController();
  final _givingAccountController = TextEditingController();
  final _givingNameController = TextEditingController();
  final _givingBankController = TextEditingController();
  final ExtensionService _service = ExtensionService.instance;
  final SettingsService _settings = SettingsService.instance;

  @override
  void initState() {
    super.initState();
    _service.init();
    _supportController.text = _settings.supportUrl;
    _givingAccountController.text = _settings.givingAccountNumber;
    _givingNameController.text = _settings.givingAccountName;
    _givingBankController.text = _settings.givingBankName;
  }

  @override
  void dispose() {
    _linkController.dispose();
    _registryController.dispose();
    _supportController.dispose();
    _givingAccountController.dispose();
    _givingNameController.dispose();
    _givingBankController.dispose();
    super.dispose();
  }

  Future<void> _installFromLink() async {
    final link = _linkController.text.trim();
    if (link.isEmpty) return;
    final error = await _service.installFromUrl(link);
    if (!mounted) return;
    if (error == null) {
      _linkController.clear();
      GlassSnackbar.show(
        context,
        type: SnackType.success,
        title: 'Extension installed',
        message: 'Enable it below to start using it.',
      );
    } else {
      GlassSnackbar.show(
        context,
        type: SnackType.error,
        title: 'Install failed',
        message: error,
      );
    }
  }

  Future<void> _installFromFile() async {
    const group = XTypeGroup(
      label: 'Chancel extension',
      extensions: ['json', 'chancelext'],
    );
    final file = await openFile(acceptedTypeGroups: [group]);
    if (file == null) return;
    final error = await _service.installFromPath(file.path);
    if (!mounted || error == null) return;
    GlassSnackbar.show(
      context,
      type: SnackType.error,
      title: 'Install failed',
      message: error,
    );
  }

  Future<void> _addRegistry() async {
    final link = _registryController.text.trim();
    if (link.isEmpty) return;
    final error = await _service.addRegistry(link);
    if (!mounted) return;
    if (error == null) {
      _registryController.clear();
    } else {
      GlassSnackbar.show(
        context,
        type: SnackType.error,
        title: 'Registry failed',
        message: error,
      );
    }
  }

  Future<void> _openSupport() async {
    final url = Uri.tryParse(_settings.supportUrl);
    if (url == null || !(url.isScheme('http') || url.isScheme('https'))) {
      return;
    }
    await launchUrl(url, mode: LaunchMode.externalApplication);
  }

  Widget _field(
    TextEditingController controller,
    String hint,
    Color color,
  ) {
    return TextField(
      controller: controller,
      style: OutfitStyle.get(fontSize: 12, color: color),
      decoration: glassInputDecoration(context: context, hintText: hint),
    );
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return AnimatedBuilder(
      animation: _service,
      builder: (context, _) {
        return SettingsScrollColumn(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const SectionLabel('Install', fontSize: 12),
              const SizedBox(height: 8),
              GlassMorphicCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    TextField(
                      controller: _linkController,
                      style: OutfitStyle.get(
                        fontSize: 12,
                        color: colors.textPrimary,
                      ),
                      decoration: glassInputDecoration(
                        context: context,
                        hintText: 'https://…/extension.json',
                      ),
                    ),
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        GlassButton(
                          label: 'Install from link',
                          isPrimary: true,
                          onPressed: _installFromLink,
                        ),
                        const SizedBox(width: 8),
                        GlassButton(
                          label: 'Choose file',
                          onPressed: _installFromFile,
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 18),
              const SectionLabel('Registries', fontSize: 12),
              const SizedBox(height: 8),
              GlassMorphicCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    TextField(
                      controller: _registryController,
                      style: OutfitStyle.get(
                        fontSize: 12,
                        color: colors.textPrimary,
                      ),
                      decoration: glassInputDecoration(
                        context: context,
                        hintText: 'https://github.com/owner/repo',
                      ),
                    ),
                    const SizedBox(height: 8),
                    GlassButton(label: 'Add registry', onPressed: _addRegistry),
                    for (final url in _service.registries) ...[
                      Padding(
                        padding: const EdgeInsets.only(top: 8),
                        child: Row(
                          children: [
                            Expanded(
                              child: Text(
                                url,
                                overflow: TextOverflow.ellipsis,
                                style: OutfitStyle.get(
                                  fontSize: 11,
                                  color: colors.textSecondary,
                                ),
                              ),
                            ),
                            Text(
                              '${_service.registryEntries(url).length}',
                              style: OutfitStyle.get(
                                fontSize: 11,
                                color: colors.textSecondary,
                              ),
                            ),
                            IconButton(
                              icon: const Icon(Icons.refresh, size: 16),
                              tooltip: 'Refresh',
                              onPressed: () async {
                                final error =
                                    await _service.refreshRegistry(url);
                                if (!context.mounted || error == null) return;
                                GlassSnackbar.show(
                                  context,
                                  type: SnackType.error,
                                  title: 'Registry refresh failed',
                                  message: error,
                                );
                              },
                            ),
                            IconButton(
                              icon: const Icon(Icons.close, size: 16),
                              tooltip: 'Remove',
                              onPressed: () => _service.removeRegistry(url),
                            ),
                          ],
                        ),
                      ),
                      for (final entry in _service.registryEntries(url))
                        Padding(
                          padding: const EdgeInsets.only(top: 6, left: 8),
                          child: Row(
                            children: [
                              Expanded(
                                child: Text(
                                  entry.manifest.name,
                                  style: OutfitStyle.get(
                                    fontSize: 11.5,
                                    color: colors.textPrimary,
                                  ),
                                ),
                              ),
                              GlassButton(
                                label: 'Install',
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 9,
                                  vertical: 5,
                                ),
                                fontSize: 10.5,
                                onPressed: () async {
                                  final error = await _service.installFromUrl(
                                    entry.url,
                                  );
                                  if (!context.mounted || error == null) return;
                                  GlassSnackbar.show(
                                    context,
                                    type: SnackType.error,
                                    title: 'Install failed',
                                    message: error,
                                  );
                                },
                              ),
                            ],
                          ),
                        ),
                    ],
                  ],
                ),
              ),
              const SizedBox(height: 18),
              const SectionLabel('Installed extensions', fontSize: 12),
              const SizedBox(height: 8),
              if (_service.installed.isEmpty)
                Text(
                  'No extensions installed.',
                  style: OutfitStyle.get(
                    fontSize: 12,
                    color: colors.textSecondary,
                  ),
                ),
              for (final extension in _service.installed)
                GlassMorphicCard(
                  child: Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              extension.manifest.name,
                              style: OutfitStyle.get(
                                fontSize: 12.5,
                                fontWeight: FontWeight.w600,
                                color: colors.textPrimary,
                              ),
                            ),
                            Text(
                              '${extension.manifest.version} · '
                              '${extension.manifest.capabilities.map((c) => c.value).join(', ')}',
                              style: OutfitStyle.get(
                                fontSize: 10.5,
                                color: colors.textSecondary,
                              ),
                            ),
                          ],
                        ),
                      ),
                      IconButton(
                        icon: const Icon(Icons.arrow_upward, size: 16),
                        tooltip: 'Higher priority',
                        onPressed: () => _service.movePriority(extension.id, -1),
                      ),
                      IconButton(
                        icon: const Icon(Icons.arrow_downward, size: 16),
                        tooltip: 'Lower priority',
                        onPressed: () => _service.movePriority(extension.id, 1),
                      ),
                      Switch(
                        value: extension.enabled,
                        onChanged: (value) =>
                            _service.setEnabled(extension.id, value),
                      ),
                      IconButton(
                        icon: const Icon(Icons.delete_outline, size: 16),
                        tooltip: 'Uninstall',
                        onPressed: () => _service.uninstall(extension.id),
                      ),
                    ],
                  ),
                ),
              const SizedBox(height: 18),
              const SectionLabel('Support', fontSize: 12),
              const SizedBox(height: 8),
              GlassMorphicCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _field(_supportController, 'https://…/donate', colors.textPrimary),
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        GlassButton(
                          label: 'Save link',
                          onPressed: () => setState(
                            () =>
                                _settings.supportUrl =
                                    _supportController.text.trim(),
                          ),
                        ),
                        const SizedBox(width: 8),
                        if (_settings.supportUrl.isNotEmpty)
                          GlassButton(
                            label: 'Open support page',
                            onPressed: _openSupport,
                          ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    const SectionLabel('Giving display', fontSize: 11),
                    const SizedBox(height: 6),
                    _field(
                      _givingAccountController,
                      'Account number',
                      colors.textPrimary,
                    ),
                    const SizedBox(height: 6),
                    _field(
                      _givingNameController,
                      'Account name',
                      colors.textPrimary,
                    ),
                    const SizedBox(height: 6),
                    _field(
                      _givingBankController,
                      'Bank name',
                      colors.textPrimary,
                    ),
                    const SizedBox(height: 8),
                    GlassButton(
                      label: 'Save giving details',
                      onPressed: () => setState(() {
                        _settings.givingAccountNumber =
                            _givingAccountController.text;
                        _settings.givingAccountName = _givingNameController.text;
                        _settings.givingBankName = _givingBankController.text;
                      }),
                    ),
                  ],
                ),
              ),
              if (_service.lastError != null)
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Text(
                    _service.lastError!,
                    style: OutfitStyle.get(
                      fontSize: 11,
                      color: colors.roseDanger,
                    ),
                  ),
                ),
            ],
          ),
        );
      },
    );
  }
}
