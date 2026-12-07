import 'package:flutter/material.dart';
import 'package:file_selector/file_selector.dart';

import '../../models/extension_models.dart';
import '../../services/extension_service.dart';
import '../../services/theme_service.dart';
import '../glass_widgets.dart';
import 'settings_content.dart';

/// Install and manage user-supplied extension packages and registries.
///
/// Installing a package only stores a pointer to its content. The download
/// that follows is surfaced on the installed card (progress, "Ready to use",
/// or a Retry action) so an operator never sits on a dead-looking install.
class SettingsExtensionsSection extends StatefulWidget {
  const SettingsExtensionsSection({super.key});

  @override
  State<SettingsExtensionsSection> createState() =>
      _SettingsExtensionsSectionState();
}

class _SettingsExtensionsSectionState extends State<SettingsExtensionsSection> {
  final _linkController = TextEditingController();
  final _registryController = TextEditingController();
  final ExtensionService _service = ExtensionService.instance;
  bool _installing = false;
  bool _addingRegistry = false;
  bool _syncingAll = false;
  final Set<String> _retrying = {};

  @override
  void initState() {
    super.initState();
    _service.init();
  }

  @override
  void dispose() {
    _linkController.dispose();
    _registryController.dispose();
    super.dispose();
  }

  Future<void> _installFromLink() async {
    final link = _linkController.text.trim();
    if (link.isEmpty || _installing) return;
    setState(() => _installing = true);
    final error = await _service.installFromUrl(link);
    if (!mounted) return;
    setState(() => _installing = false);
    if (error == null) {
      _linkController.clear();
      GlassSnackbar.show(
        context,
        type: SnackType.success,
        title: 'Extension added',
        message: 'Downloading its content — watch the status on its card.',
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
    if (_installing) return;
    const group = XTypeGroup(
      label: 'Chancel extension',
      extensions: ['json', 'chancelext'],
    );
    final file = await openFile(acceptedTypeGroups: [group]);
    if (file == null) return;
    setState(() => _installing = true);
    final error = await _service.installFromPath(file.path);
    if (!mounted) return;
    setState(() => _installing = false);
    if (error != null) {
      GlassSnackbar.show(
        context,
        type: SnackType.error,
        title: 'Install failed',
        message: error,
      );
    }
  }

  Future<void> _addRegistry() async {
    final link = _registryController.text.trim();
    if (link.isEmpty || _addingRegistry) return;
    setState(() => _addingRegistry = true);
    final error = await _service.addRegistry(link);
    if (!mounted) return;
    setState(() => _addingRegistry = false);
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

  Future<void> _installRegistryEntry(String url) async {
    setState(() => _installing = true);
    final error = await _service.installFromUrl(url);
    if (!mounted) return;
    setState(() => _installing = false);
    if (error != null) {
      GlassSnackbar.show(
        context,
        type: SnackType.error,
        title: 'Install failed',
        message: error,
      );
    }
  }

  Future<void> _retry(String id) async {
    if (_retrying.contains(id)) return;
    setState(() => _retrying.add(id));
    final error = await _service.retrySync(id);
    if (!mounted) return;
    setState(() => _retrying.remove(id));
    if (error != null) {
      GlassSnackbar.show(
        context,
        type: SnackType.error,
        title: 'Retry failed',
        message: error,
      );
    }
  }

  /// Manual fallback for an agent-driven edit: re-read state.json and rebuild
  /// every cache. The CLI can also trigger this with `--sync`.
  Future<void> _syncAll() async {
    if (_syncingAll) return;
    setState(() => _syncingAll = true);
    await _service.reloadState();
    String? error;
    for (final extension in _service.installed) {
      error = await _service.retrySync(extension.id);
      if (error != null) break;
    }
    if (!mounted) return;
    setState(() => _syncingAll = false);
    GlassSnackbar.show(
      context,
      type: error == null ? SnackType.success : SnackType.error,
      title: error == null ? 'Extensions synced' : 'Sync failed',
      message: error ?? 'Content reloaded from its current sources.',
    );
  }

  static String _label(ExtensionCapability capability) => switch (capability) {
    ExtensionCapability.songProvider => 'Songs',
    ExtensionCapability.scriptureProvider => 'Scripture',
    ExtensionCapability.lyricsProvider => 'Lyrics',
  };

  static String _size(int bytes) =>
      '${(bytes / 1024 / 1024).toStringAsFixed(1)} MB';

  Widget _status(BuildContext context, InstalledExtension extension) {
    final colors = context.colors;
    final status = _service.syncStatus(extension.id);

    switch (status.state) {
      case ExtensionSyncState.pending:
        return Row(
          children: [
            SizedBox(
              width: 12,
              height: 12,
              child: CircularProgressIndicator(
                strokeWidth: 1.5,
                color: colors.goldPrimary,
              ),
            ),
            const SizedBox(width: 8),
            Text(
              'Preparing content…',
              style: OutfitStyle.get(fontSize: 11, color: colors.textSecondary),
            ),
          ],
        );
      case ExtensionSyncState.downloading:
        final total = status.total;
        final fraction = total != null && total > 0
            ? (status.received / total).clamp(0.0, 1.0).toDouble()
            : null;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              total == null
                  ? 'Downloading content · ${_size(status.received)}'
                  : 'Downloading content · ${_size(status.received)} / ${_size(total)}',
              style: OutfitStyle.get(fontSize: 11, color: colors.textSecondary),
            ),
            const SizedBox(height: 5),
            LinearProgressIndicator(
              value: fraction,
              minHeight: 4,
              color: colors.goldPrimary,
              backgroundColor: colors.surfaceVariant,
            ),
          ],
        );
      case ExtensionSyncState.indexing:
        return Row(
          children: [
            SizedBox(
              width: 12,
              height: 12,
              child: CircularProgressIndicator(
                strokeWidth: 1.5,
                color: colors.goldPrimary,
              ),
            ),
            const SizedBox(width: 8),
            Text(
              'Indexing content…',
              style: OutfitStyle.get(fontSize: 11, color: colors.textSecondary),
            ),
          ],
        );
      case ExtensionSyncState.ready:
        return Row(
          children: [
            Icon(Icons.check_circle_outline, size: 14, color: colors.live),
            const SizedBox(width: 6),
            Expanded(
              child: Text(
                status.detail != null && status.detail!.isNotEmpty
                    ? 'Ready to use · ${status.detail}'
                    : 'Ready to use',
                style: OutfitStyle.get(fontSize: 11, color: colors.live),
              ),
            ),
          ],
        );
      case ExtensionSyncState.failed:
        return Row(
          children: [
            Icon(Icons.error_outline, size: 14, color: colors.roseDanger),
            const SizedBox(width: 6),
            Expanded(
              child: Text(
                'Download failed. Content is not available yet.',
                style: OutfitStyle.get(fontSize: 11, color: colors.roseDanger),
              ),
            ),
            TextButton(
              onPressed: _retrying.contains(extension.id)
                  ? null
                  : () => _retry(extension.id),
              child: Text(
                _retrying.contains(extension.id) ? 'Retrying…' : 'Retry',
                style: OutfitStyle.get(
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                  color: colors.goldPrimary,
                ),
              ),
            ),
          ],
        );
    }
  }

  Widget _installedRow(BuildContext context, InstalledExtension extension) {
    final colors = context.colors;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  extension.manifest.name,
                  style: OutfitStyle.get(
                    fontSize: 15,
                    fontWeight: FontWeight.w800,
                    color: colors.textPrimary,
                  ),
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
                onChanged: (value) => _service.setEnabled(extension.id, value),
              ),
              IconButton(
                icon: const Icon(Icons.delete_outline, size: 16),
                tooltip: 'Uninstall',
                onPressed: () => _service.uninstall(extension.id),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Wrap(
            spacing: 8,
            children: [
              for (final capability in extension.manifest.capabilities)
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 7,
                    vertical: 3,
                  ),
                  decoration: BoxDecoration(
                    color: colors.primary.withAlpha(26),
                    borderRadius: BorderRadius.circular(5),
                  ),
                  child: Text(
                    _label(capability),
                    style: OutfitStyle.get(
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      color: colors.primary,
                    ),
                  ),
                ),
              Text(
                extension.manifest.version,
                style: OutfitStyle.get(
                  fontSize: 11.5,
                  color: colors.textSecondary,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          _status(context, extension),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return AnimatedBuilder(
      animation: _service,
      builder: (context, _) {
        final installed = _service.installed;
        return ValueListenableBuilder<Map<String, ExtensionSyncStatus>>(
          valueListenable: _service.syncStatuses,
          builder: (context, statuses, _) {
            final sources = Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                SettingsGroup(
                  title: 'Install a package',
                  description:
                      'Add a package by link or file. Content downloads once, then stays offline.',
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      SettingsField(
                        label: 'Package URL',
                        description: 'A direct link to extension.json.',
                        child: TextField(
                          controller: _linkController,
                          style: OutfitStyle.get(
                            fontSize: 14,
                            color: colors.textPrimary,
                          ),
                          decoration: glassInputDecoration(
                            context: context,
                            hintText: 'https://…/extension.json',
                          ),
                        ),
                      ),
                      Row(
                        children: [
                          SizedBox(
                            height: 38,
                            child: GlassButton(
                              label: _installing
                                  ? 'Installing…'
                                  : 'Install from link',
                              isPrimary: true,
                              onPressed: _installing ? null : _installFromLink,
                            ),
                          ),
                          const SizedBox(width: 10),
                          SizedBox(
                            height: 38,
                            child: GlassButton(
                              label: 'Choose file',
                              onPressed: _installing ? null : _installFromFile,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 26),
                SettingsGroup(
                  title: 'Registries',
                  description:
                      'A registry lists packages you can install. Only add sources you trust.',
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      SettingsField(
                        label: 'Registry URL',
                        child: TextField(
                          controller: _registryController,
                          style: OutfitStyle.get(
                            fontSize: 14,
                            color: colors.textPrimary,
                          ),
                          decoration: glassInputDecoration(
                            context: context,
                            hintText: 'https://github.com/owner/repo',
                          ),
                        ),
                      ),
                      SizedBox(
                        height: 38,
                        child: GlassButton(
                          label: _addingRegistry ? 'Adding…' : 'Add registry',
                          onPressed: _addingRegistry ? null : _addRegistry,
                        ),
                      ),
                      const SizedBox(height: 12),
                      for (final url in _service.registries) ...[
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                url,
                                overflow: TextOverflow.ellipsis,
                                style: OutfitStyle.get(
                                  fontSize: 12,
                                  color: colors.textSecondary,
                                ),
                              ),
                            ),
                            Text(
                              '${_service.registryEntries(url).length}',
                              style: OutfitStyle.get(
                                fontSize: 12,
                                color: colors.textSecondary,
                              ),
                            ),
                            IconButton(
                              icon: const Icon(Icons.refresh, size: 16),
                              tooltip: 'Refresh',
                              onPressed: () async {
                                final error = await _service.refreshRegistry(
                                  url,
                                );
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
                        for (final entry in _service.registryEntries(url))
                          Padding(
                            padding: const EdgeInsets.only(left: 10, top: 4),
                            child: Row(
                              children: [
                                Expanded(
                                  child: Text(
                                    entry.manifest.name,
                                    style: OutfitStyle.get(
                                      fontSize: 12.5,
                                      color: colors.textPrimary,
                                    ),
                                  ),
                                ),
                                TextButton(
                                  onPressed: _installing
                                      ? null
                                      : () => _installRegistryEntry(entry.url),
                                  child: Text(
                                    'Install',
                                    style: OutfitStyle.get(
                                      fontSize: 12,
                                      fontWeight: FontWeight.w700,
                                      color: colors.primary,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                      ],
                    ],
                  ),
                ),
              ],
            );

            final packages = Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Icon(
                      Icons.inventory_2_outlined,
                      size: 18,
                      color: colors.primary,
                    ),
                    const SizedBox(width: 8),
                    Text(
                      'Installed packages',
                      style: OutfitStyle.get(
                        fontSize: 16,
                        fontWeight: FontWeight.w800,
                        color: colors.textPrimary,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Text(
                      '${installed.length}',
                      style: OutfitStyle.get(
                        fontSize: 12,
                        color: colors.textSecondary,
                      ),
                    ),
                    const Spacer(),
                    TextButton(
                      onPressed: _syncingAll ? null : _syncAll,
                      child: Text(
                        _syncingAll ? 'Syncing…' : 'Sync all',
                        style: OutfitStyle.get(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          color: colors.primary,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                Container(
                  width: 40,
                  height: 2,
                  color: colors.primary.withAlpha(140),
                ),
                const SizedBox(height: 10),
                if (installed.isEmpty)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 24),
                    child: Text(
                      'No packages yet. Add one from a link or registry.',
                      style: OutfitStyle.get(
                        fontSize: 12.5,
                        color: colors.textSecondary,
                      ),
                    ),
                  ),
                for (final extension in installed) ...[
                  _installedRow(context, extension),
                  Divider(height: 1, color: colors.divider),
                ],
                const SizedBox(height: 24),
                SettingsGroup(
                  title: 'Content tooling',
                  description:
                      'Agents add songs with scripts/extension_songs.py. Repo is the default; --local and --both are available.',
                  child: const SizedBox.shrink(),
                ),
              ],
            );

            return LayoutBuilder(
              builder: (context, constraints) {
                if (constraints.maxWidth < 700) {
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [sources, const SizedBox(height: 26), packages],
                  );
                }
                return Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(child: sources),
                    const SizedBox(width: 32),
                    Expanded(child: packages),
                  ],
                );
              },
            );
          },
        );
      },
    );
  }
}
