import 'package:flutter/material.dart';
import 'package:file_selector/file_selector.dart';

import '../../models/extension_models.dart';
import '../../services/extension_service.dart';
import '../../services/theme_service.dart';
import '../glass_widgets.dart';
import 'settings_scroll_column.dart';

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

  Widget _installedCard(BuildContext context, InstalledExtension extension) {
    final colors = context.colors;
    return GlassMorphicCard(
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
                      style: OutfitStyle.get(
                        fontSize: 14,
                        fontWeight: FontWeight.w700,
                        color: colors.textPrimary,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Wrap(
                      spacing: 6,
                      children: [
                        for (final capability
                            in extension.manifest.capabilities)
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 6,
                              vertical: 2,
                            ),
                            decoration: BoxDecoration(
                              color: colors.goldPrimary.withAlpha(28),
                              borderRadius: BorderRadius.circular(5),
                              border: Border.all(
                                color: colors.goldPrimary.withAlpha(70),
                              ),
                            ),
                            child: Text(
                              _label(capability),
                              style: OutfitStyle.get(
                                fontSize: 12,
                                fontWeight: FontWeight.w700,
                                color: colors.goldPrimary,
                              ),
                            ),
                          ),
                        Text(
                          extension.manifest.version,
                          style: OutfitStyle.get(
                            fontSize: 13,
                            color: colors.textSecondary,
                          ),
                        ),
                      ],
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
                onChanged: (value) => _service.setEnabled(extension.id, value),
              ),
              IconButton(
                icon: const Icon(Icons.delete_outline, size: 16),
                tooltip: 'Uninstall',
                onPressed: () => _service.uninstall(extension.id),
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
        return SettingsScrollColumn(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const SectionLabel(
                'Install',
                fontSize: 15,
                fontWeight: FontWeight.w800,
                isUppercase: false,
              ),
              const SizedBox(height: 4),
              Text(
                'Add a package by link or file. Content downloads once and is cached.',
                style: OutfitStyle.get(
                  fontSize: 12,
                  color: colors.textSecondary,
                ),
              ),
              const SizedBox(height: 10),
              GlassMorphicCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Add a package, then wait for “Ready to use” on its card. '
                      'Content is downloaded once and cached — songs, lyrics '
                      'and translations appear after that.',
                      style: OutfitStyle.get(
                        fontSize: 12,
                        color: colors.textSecondary,
                      ),
                    ),
                    const SizedBox(height: 10),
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
                          label: _installing
                              ? 'Installing…'
                              : 'Install from link',
                          isPrimary: true,
                          onPressed: _installing ? null : _installFromLink,
                        ),
                        const SizedBox(width: 8),
                        GlassButton(
                          label: 'Choose file',
                          onPressed: _installing ? null : _installFromFile,
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 18),
              const SectionLabel(
                'Content tooling',
                fontSize: 15,
                fontWeight: FontWeight.w800,
                isUppercase: false,
              ),
              const SizedBox(height: 4),
              Text(
                'Agent-friendly authoring lives in scripts/extension_songs.py.',
                style: OutfitStyle.get(
                  fontSize: 12,
                  color: colors.textSecondary,
                ),
              ),
              const SizedBox(height: 10),
              GlassMorphicCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Add songs to an extension’s content with '
                      'scripts/extension_songs.py (agent-friendly CLI). '
                      'Repo is the default; --local, --both and --sync are '
                      'available. A --sync marker reloads content live.',
                      style: OutfitStyle.get(
                        fontSize: 12,
                        color: colors.textSecondary,
                      ),
                    ),
                    const SizedBox(height: 10),
                    GlassButton(
                      label: _syncingAll ? 'Syncing…' : 'Sync all content',
                      onPressed: _syncingAll ? null : _syncAll,
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 18),
              const SectionLabel(
                'Installed extensions',
                fontSize: 15,
                fontWeight: FontWeight.w800,
                isUppercase: false,
              ),
              const SizedBox(height: 4),
              Text(
                'Enable, prioritise or remove the packages you have added.',
                style: OutfitStyle.get(
                  fontSize: 12,
                  color: colors.textSecondary,
                ),
              ),
              const SizedBox(height: 10),
              // Download progress ticks are frequent. Listen to the cache's
              // own notifier here instead of forwarding them through
              // ExtensionService (which would rebuild the song index).
              ValueListenableBuilder<Map<String, ExtensionSyncStatus>>(
                valueListenable: _service.syncStatuses,
                builder: (context, statuses, _) => Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (_service.installed.isEmpty)
                      GlassMorphicCard(
                        child: Text(
                          'No extensions installed yet. Add one above to extend '
                          'the song library, lyrics or translations.',
                          style: OutfitStyle.get(
                            fontSize: 11.5,
                            color: colors.textSecondary,
                          ),
                        ),
                      ),
                    for (final extension in _service.installed) ...[
                      _installedCard(context, extension),
                      const SizedBox(height: 8),
                    ],
                  ],
                ),
              ),
              const SizedBox(height: 10),
              const SectionLabel(
                'Registries',
                fontSize: 15,
                fontWeight: FontWeight.w800,
                isUppercase: false,
              ),
              const SizedBox(height: 4),
              Text(
                'Registries list packages you can install. Only add sources you trust.',
                style: OutfitStyle.get(
                  fontSize: 12,
                  color: colors.textSecondary,
                ),
              ),
              const SizedBox(height: 10),
              GlassMorphicCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Registries list packages you can install. Only add sources you trust.',
                      style: OutfitStyle.get(
                        fontSize: 12,
                        color: colors.textSecondary,
                      ),
                    ),
                    const SizedBox(height: 10),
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
                    GlassButton(
                      label: _addingRegistry ? 'Adding…' : 'Add registry',
                      onPressed: _addingRegistry ? null : _addRegistry,
                    ),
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
                                  fontSize: 13,
                                  color: colors.textSecondary,
                                ),
                              ),
                            ),
                            Text(
                              '${_service.registryEntries(url).length}',
                              style: OutfitStyle.get(
                                fontSize: 13,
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
                                fontSize: 12,
                                onPressed: _installing
                                    ? null
                                    : () => _installRegistryEntry(entry.url),
                              ),
                            ],
                          ),
                        ),
                    ],
                  ],
                ),
              ),
              if (_service.lastError != null)
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Text(
                    _service.lastError!,
                    style: OutfitStyle.get(
                      fontSize: 13,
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
