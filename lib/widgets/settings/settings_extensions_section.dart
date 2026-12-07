import 'package:flutter/material.dart';
import 'package:file_selector/file_selector.dart';

import '../../models/extension_models.dart';
import '../../services/extension_service.dart';
import '../../services/theme_service.dart';
import '../glass_widgets.dart';
import 'settings_content.dart';

enum _PackageAction { raise, lower, uninstall }

/// Install and manage user-supplied extension packages and registries.
///
/// Installing a package only stores a pointer to its content. The download
/// that follows is surfaced on the installed row (progress, "Ready to use",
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
        message: 'Downloading its content — watch the status on its row.',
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
              style: OutfitStyle.get(fontSize: 13, color: colors.textSecondary),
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
              style: OutfitStyle.get(fontSize: 13, color: colors.textSecondary),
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
              style: OutfitStyle.get(fontSize: 13, color: colors.textSecondary),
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
                style: OutfitStyle.get(fontSize: 13, color: colors.live),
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
                style: OutfitStyle.get(fontSize: 13, color: colors.roseDanger),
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
    final capabilities = extension.manifest.capabilities
        .map(_label)
        .join(' · ');

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 13),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      extension.manifest.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: OutfitStyle.get(
                        fontSize: 15,
                        fontWeight: FontWeight.w800,
                        color: colors.textPrimary,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      'v${extension.manifest.version}'
                      '${capabilities.isEmpty ? '' : ' · $capabilities'}',
                      style: OutfitStyle.get(
                        fontSize: 13,
                        color: colors.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 10),
              Switch(
                value: extension.enabled,
                activeThumbColor: colors.goldPrimary,
                onChanged: (value) => _service.setEnabled(extension.id, value),
              ),
              PopupMenuButton<_PackageAction>(
                tooltip: 'Package actions',
                icon: Icon(
                  Icons.more_horiz,
                  size: 18,
                  color: colors.textSecondary,
                ),
                onSelected: (action) {
                  switch (action) {
                    case _PackageAction.raise:
                      _service.movePriority(extension.id, -1);
                    case _PackageAction.lower:
                      _service.movePriority(extension.id, 1);
                    case _PackageAction.uninstall:
                      _service.uninstall(extension.id);
                  }
                },
                itemBuilder: (context) => const [
                  PopupMenuItem(
                    value: _PackageAction.raise,
                    child: Text('Move up'),
                  ),
                  PopupMenuItem(
                    value: _PackageAction.lower,
                    child: Text('Move down'),
                  ),
                  PopupMenuItem(
                    value: _PackageAction.uninstall,
                    child: Text('Uninstall'),
                  ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 8),
          _status(context, extension),
        ],
      ),
    );
  }

  Widget _registryBlock(BuildContext context, String url) {
    final colors = context.colors;
    final entries = _service.registryEntries(url);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.public, size: 14, color: colors.textSecondary),
              const SizedBox(width: 7),
              Expanded(
                child: Text(
                  url,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: OutfitStyle.get(
                    fontSize: 13,
                    color: colors.textSecondary,
                  ),
                ),
              ),
              IconButton(
                icon: const Icon(Icons.refresh, size: 16),
                tooltip: 'Refresh',
                visualDensity: VisualDensity.compact,
                onPressed: () async {
                  final error = await _service.refreshRegistry(url);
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
                visualDensity: VisualDensity.compact,
                onPressed: () => _service.removeRegistry(url),
              ),
            ],
          ),
          if (entries.isEmpty)
            Padding(
              padding: const EdgeInsets.only(left: 21, top: 2),
              child: Text(
                'No packages listed.',
                style: OutfitStyle.get(fontSize: 13, color: colors.textMuted),
              ),
            )
          else
            for (final entry in entries)
              Container(
                margin: const EdgeInsets.only(left: 21, top: 5),
                padding: const EdgeInsets.only(left: 9),
                decoration: BoxDecoration(
                  border: Border(
                    left: BorderSide(color: colors.divider, width: 1),
                  ),
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        entry.manifest.name,
                        style: OutfitStyle.get(
                          fontSize: 13,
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
                          fontSize: 13,
                          fontWeight: FontWeight.w700,
                          color: colors.primary,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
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
                      'Add a package by link or file. Content downloads once, '
                      'then stays offline.',
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      SettingsField(
                        label: 'Package URL',
                        description: 'A direct link to extension.json.',
                        maxWidth: double.infinity,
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
                              fontSize: 13,
                              isPrimary: true,
                              onPressed: _installing ? null : _installFromLink,
                            ),
                          ),
                          const SizedBox(width: 8),
                          SizedBox(
                            height: 38,
                            child: GlassButton(
                              label: 'Choose file',
                              fontSize: 13,
                              onPressed: _installing ? null : _installFromFile,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 30),
                SettingsGroup(
                  title: 'Registries',
                  description:
                      'A registry lists packages you can install. Only add '
                      'sources you trust.',
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      SettingsField(
                        label: 'Registry URL',
                        maxWidth: double.infinity,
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
                      Align(
                        alignment: Alignment.centerLeft,
                        child: SizedBox(
                          height: 38,
                          child: GlassButton(
                            label: _addingRegistry ? 'Adding…' : 'Add registry',
                            onPressed: _addingRegistry ? null : _addRegistry,
                          ),
                        ),
                      ),
                      if (_service.registries.isEmpty)
                        const SettingsHint(
                          'No registries yet. Add a registry URL above to browse '
                          'packages.',
                        )
                      else ...[
                        const SizedBox(height: 6),
                        for (final url in _service.registries) ...[
                          Divider(height: 1, color: colors.divider),
                          _registryBlock(context, url),
                        ],
                      ],
                    ],
                  ),
                ),
              ],
            );

            final packages = Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                SettingsGroup(
                  title: 'Installed packages',
                  description: installed.isEmpty
                      ? 'Nothing installed yet.'
                      : '${installed.length} package'
                            '${installed.length == 1 ? '' : 's'} · '
                            'priority runs top to bottom.',
                  trailing: TextButton(
                    onPressed: _syncingAll ? null : _syncAll,
                    style: TextButton.styleFrom(
                      padding: EdgeInsets.zero,
                      minimumSize: const Size(0, 28),
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    ),
                    child: Text(
                      _syncingAll ? 'Syncing…' : 'Sync all',
                      style: OutfitStyle.get(
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                        color: colors.primary,
                      ),
                    ),
                  ),
                  child: installed.isEmpty
                      ? Padding(
                          padding: const EdgeInsets.symmetric(vertical: 16),
                          child: Text(
                            'Install a package from a link, file or registry '
                            'to add songs, scripture or lyrics.',
                            style: OutfitStyle.get(
                              fontSize: 13,
                              height: 1.35,
                              color: colors.textSecondary,
                            ),
                          ),
                        )
                      : SettingsRows(
                          children: [
                            for (final extension in installed)
                              _installedRow(context, extension),
                          ],
                        ),
                ),
                const SizedBox(height: 18),
                const SettingsHint(
                  'Agents add songs with scripts/extension_songs.py. The repo '
                  'is the default; --local and --both write to this install.',
                  icon: Icons.terminal,
                ),
              ],
            );

            return SettingsColumns(left: sources, right: packages);
          },
        );
      },
    );
  }
}
