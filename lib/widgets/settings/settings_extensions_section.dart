import 'dart:async';

import 'package:file_selector/file_selector.dart';
import 'package:flutter/material.dart';

import '../../models/extension_models.dart';
import '../../services/extension_service.dart';
import '../../services/extension_source_groups.dart';
import '../../services/song_engine.dart';
import '../../services/theme_service.dart';
import '../glass_widgets.dart';
import 'settings_content.dart';

enum _PackageAction { raise, lower, uninstall }

/// Install and manage user-supplied extension packages and registries.
///
/// The pane is built around one job: bringing a package in without making the
/// operator decode a form. A single install hero accepts a link or a file.
/// Below it, every source is one parent card — a configured registry, a direct
/// link, or this device — and the packages it supplied sit inside it with their
/// capabilities, live download state and the controls that matter. A package
/// card therefore never floats beside its registry: the nesting itself says
/// where the bytes came from.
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
  final Set<String> _refreshingRegistries = {};
  final Set<String> _installingEntries = {};

  @override
  void initState() {
    super.initState();
    _service.init();
    // Opening this pane is also a natural moment to look for a new release.
    // The service throttles the check, so tabbing through Settings is cheap.
    _service.refreshRegistriesIfStale().then((_) {
      if (mounted) setState(() {});
    });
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
    if (file == null || !mounted) return;
    setState(() => _installing = true);
    final error = await _service.installFromPath(file.path);
    if (!mounted) return;
    setState(() => _installing = false);
    if (error == null) {
      GlassSnackbar.show(
        context,
        type: SnackType.success,
        title: 'Extension added',
        message: '“${file.name}” is downloading its content now.',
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

  Future<void> _addRegistry() async {
    final link = _registryController.text.trim();
    if (link.isEmpty || _addingRegistry) return;
    setState(() => _addingRegistry = true);
    final error = await _service.addRegistry(link);
    if (!mounted) return;
    setState(() => _addingRegistry = false);
    if (error == null) {
      _registryController.clear();
      GlassSnackbar.show(
        context,
        type: SnackType.success,
        title: 'Registry added',
        message: 'Its packages appear under it in Sources.',
      );
    } else {
      GlassSnackbar.show(
        context,
        type: SnackType.error,
        title: 'Registry failed',
        message: error,
      );
    }
  }

  Future<void> _installRegistryEntry(String url, String name) async {
    if (_installingEntries.contains(url)) return;
    setState(() => _installingEntries.add(url));
    final error = await _service.installFromUrl(url);
    if (!mounted) return;
    setState(() => _installingEntries.remove(url));
    if (error == null) {
      GlassSnackbar.show(
        context,
        type: SnackType.success,
        title: '$name added',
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

  Future<void> _updateAll() async {
    if (_service.isApplyingUpdates) return;
    final count = await _service.applyAvailableUpdates();
    if (!mounted) return;
    GlassSnackbar.show(
      context,
      type: count > 0 ? SnackType.success : SnackType.error,
      title: count > 0 ? 'Extensions updated' : 'Update failed',
      message: count > 0
          ? 'New content is ready. Nothing had to restart.'
          : 'The previous content still works. Retry from the package card.',
    );
  }

  Future<void> _updateOne(String id) async {
    if (_service.isApplyingUpdates) return;
    final ok = await _service.updateExtension(id);
    if (!mounted) return;
    GlassSnackbar.show(
      context,
      type: ok ? SnackType.success : SnackType.error,
      title: ok ? 'Extension updated' : 'Update failed',
      message: ok
          ? 'The new songs and content are available now.'
          : 'The previous content still works. Retry from the package card.',
    );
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

  Future<void> _refreshRegistry(String url) async {
    if (_refreshingRegistries.contains(url)) return;
    setState(() => _refreshingRegistries.add(url));
    final error = await _service.refreshRegistry(url);
    if (!mounted) return;
    setState(() => _refreshingRegistries.remove(url));
    if (error != null) {
      GlassSnackbar.show(
        context,
        type: SnackType.error,
        title: 'Registry refresh failed',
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

  Future<void> _confirmUninstall(InstalledExtension extension) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => GlassModalShell(
        width: 440,
        maxHeight: 300,
        icon: Icon(
          Icons.delete_outline_rounded,
          color: ctx.colors.roseDanger,
          size: 20,
        ),
        title: 'Uninstall ${extension.manifest.name}?',
        subtitle: 'Its cached content is removed from this computer.',
        body: Text(
          'You can add the package again at any time. Songs or translations '
          'already used elsewhere are not affected.',
          style: OutfitStyle.get(
            fontSize: 13,
            height: 1.45,
            color: ctx.colors.textSecondary,
          ),
        ),
        actions: [
          GlassButton(
            label: 'Cancel',
            onPressed: () => Navigator.of(ctx).pop(false),
          ),
          const SizedBox(width: 8),
          GlassButton(
            label: 'Uninstall',
            isDanger: true,
            icon: const Icon(Icons.delete_outline_rounded, size: 14),
            onPressed: () => Navigator.of(ctx).pop(true),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    await _service.uninstall(extension.id);
    if (!mounted) return;
    GlassSnackbar.show(
      context,
      type: SnackType.info,
      title: 'Extension removed',
      message: '${extension.manifest.name} is no longer installed.',
    );
  }

  static String _capabilityLabel(ExtensionCapability capability) =>
      switch (capability) {
        ExtensionCapability.songProvider => 'Songs',
        ExtensionCapability.scriptureProvider => 'Scripture',
        ExtensionCapability.lyricsProvider => 'Lyrics',
      };

  static String _size(int bytes) {
    if (bytes < 1024) return '$bytes B';
    if (bytes < 1024 * 1024) {
      return '${(bytes / 1024).toStringAsFixed(0)} KB';
    }
    return '${(bytes / 1024 / 1024).toStringAsFixed(1)} MB';
  }

  static String _sourceLabel(InstalledExtension extension) =>
      switch (extension.source.kind) {
        ExtensionSourceKind.asset => 'Bundled',
        ExtensionSourceKind.file => 'From file',
        ExtensionSourceKind.url => 'From link',
      };

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _service,
      builder: (context, _) {
        return ValueListenableBuilder<Map<String, ExtensionSyncStatus>>(
          valueListenable: _service.syncStatuses,
          builder: (context, statuses, _) {
            final installed = _service.installed;
            final busy = installed
                .where((e) => _service.syncStatus(e.id).isBusy)
                .length;
            final groups = groupExtensionsBySource(
              installed: installed,
              registries: _service.registries,
              entriesByRegistry: {
                for (final url in _service.registries)
                  url: _service.registryEntries(url),
              },
            );
            final installedIndex = {
              for (var i = 0; i < installed.length; i++) installed[i].id: i,
            };

            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _installHero(context),
                const SizedBox(height: 30),
                _sourcesSection(
                  context,
                  installed,
                  groups,
                  busy,
                  installedIndex,
                ),
                const SizedBox(height: 30),
                _addRegistrySection(context),
              ],
            );
          },
        );
      },
    );
  }

  Widget _installHero(BuildContext context) {
    final colors = context.colors;
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: [
            colors.goldPrimary.withAlpha(context.isDark ? 18 : 12),
            colors.surfaceVariant.withAlpha(context.isDark ? 46 : 100),
          ],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: colors.goldPrimary.withAlpha(55)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 42,
                height: 42,
                decoration: BoxDecoration(
                  color: colors.goldPrimary.withAlpha(30),
                  borderRadius: BorderRadius.circular(11),
                  border: Border.all(color: colors.goldPrimary.withAlpha(75)),
                ),
                child: Icon(
                  Icons.cloud_download_outlined,
                  size: 21,
                  color: colors.goldPrimary,
                ),
              ),
              const SizedBox(width: 13),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Add an extension',
                      style: OutfitStyle.get(
                        fontSize: 16,
                        fontWeight: FontWeight.w800,
                        color: colors.textPrimary,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      'Packages add songs, lyrics or Bible translations. The '
                      'content downloads once, then works offline.',
                      style: OutfitStyle.get(
                        fontSize: 13,
                        height: 1.4,
                        color: colors.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _linkController,
                  onSubmitted: (_) => _installFromLink(),
                  style: OutfitStyle.get(
                    fontSize: 14,
                    color: colors.textPrimary,
                  ),
                  decoration: glassInputDecoration(
                    context: context,
                    hintText: 'https://…/extension.json',
                    prefixIcon: Icon(
                      Icons.link_rounded,
                      size: 17,
                      color: colors.goldPrimary,
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 9),
              GlassButton(
                label: _installing ? 'Installing…' : 'Install link',
                fontSize: 13,
                isPrimary: true,
                icon: const Icon(Icons.download_rounded, size: 15),
                onPressed: _installing ? null : _installFromLink,
              ),
            ],
          ),
          const SizedBox(height: 13),
          Row(
            children: [
              Expanded(child: Divider(color: colors.divider)),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 12),
                child: Text(
                  'OR',
                  style: OutfitStyle.get(
                    fontSize: 10.5,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 1.4,
                    color: colors.textMuted,
                  ),
                ),
              ),
              Expanded(child: Divider(color: colors.divider)),
            ],
          ),
          const SizedBox(height: 13),
          _fileTile(context),
        ],
      ),
    );
  }

  Widget _fileTile(BuildContext context) {
    final colors = context.colors;
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: _installing ? null : _installFromFile,
        borderRadius: BorderRadius.circular(10),
        child: Container(
          padding: const EdgeInsets.fromLTRB(14, 12, 12, 12),
          decoration: BoxDecoration(
            color: colors.surfaceGlass.withAlpha(context.isDark ? 24 : 55),
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: colors.borderSubtle),
          ),
          child: Row(
            children: [
              Icon(
                Icons.upload_file_rounded,
                size: 20,
                color: _installing ? colors.textSecondary : colors.goldPrimary,
              ),
              const SizedBox(width: 11),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Choose a package file',
                      style: OutfitStyle.get(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w700,
                        color: colors.textPrimary,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '.json or .chancelext, up to 256 KB',
                      style: OutfitStyle.get(
                        fontSize: 12,
                        color: colors.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
              Icon(
                Icons.arrow_forward_rounded,
                size: 17,
                color: colors.textSecondary,
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _sourcesSection(
    BuildContext context,
    List<InstalledExtension> installed,
    List<ExtensionSourceGroup> groups,
    int busy,
    Map<String, int> installedIndex,
  ) {
    final colors = context.colors;
    final enabled = installed.where((e) => e.enabled).length;
    return SettingsGroup(
      title: 'Sources and packages',
      description: groups.isEmpty
          ? 'Nothing installed yet.'
          : 'Every registry, link or local package is listed once, with '
                'what it supplies underneath it. Provider priority runs top '
                'to bottom.',
      trailing: TextButton(
        onPressed: _syncingAll || installed.isEmpty ? null : _syncAll,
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
      child: groups.isEmpty
          ? _emptyInstalled(context)
          : Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    _StatPill(
                      icon: Icons.extension_outlined,
                      label: '${installed.length} installed',
                    ),
                    _StatPill(
                      icon: Icons.check_circle_outline,
                      label: '$enabled active',
                      color: colors.live,
                    ),
                    if (busy > 0)
                      _StatPill(
                        icon: Icons.downloading_rounded,
                        label: '$busy downloading',
                        color: colors.goldPrimary,
                      ),
                  ],
                ),
                const SizedBox(height: 10),
                _autoUpdateRow(context),
                if (_service.updateCount > 0 || _service.isApplyingUpdates) ...[
                  const SizedBox(height: 8),
                  _updateBanner(context),
                ],
                const SizedBox(height: 14),
                for (var i = 0; i < groups.length; i++) ...[
                  if (i > 0) const SizedBox(height: 12),
                  _sourceCard(
                    context,
                    groups[i],
                    installedIndex,
                    installed.length,
                  ),
                ],
              ],
            ),
    );
  }

  /// One parent card: the source, everything it offers, and the packages it
  /// supplied. Registry catalogs that are not installed appear in the same
  /// card, so a newly added registry shows its contents in place.
  Widget _sourceCard(
    BuildContext context,
    ExtensionSourceGroup group,
    Map<String, int> installedIndex,
    int installedTotal,
  ) {
    final colors = context.colors;
    final isRegistry = group.kind == ExtensionSourceGroupKind.registry;
    final isDevice = group.kind == ExtensionSourceGroupKind.device;
    final url = group.url;
    final refreshing = url != null && _refreshingRegistries.contains(url);
    final catalogMissing = isRegistry && group.catalogCount == 0;
    final icon = switch (group.kind) {
      ExtensionSourceGroupKind.registry => Icons.public_rounded,
      ExtensionSourceGroupKind.direct => Icons.link_rounded,
      ExtensionSourceGroupKind.device => Icons.computer_rounded,
    };
    final subtitle = switch (group.kind) {
      ExtensionSourceGroupKind.registry => url ?? 'Registry catalog',
      ExtensionSourceGroupKind.direct => url ?? 'Installed from a direct link',
      ExtensionSourceGroupKind.device =>
        'Packages from a file, or bundled with Chancel.',
    };

    return Container(
      decoration: BoxDecoration(
        color: colors.surfaceVariant.withAlpha(context.isDark ? 30 : 66),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: colors.borderSubtle),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: EdgeInsets.fromLTRB(13, 11, isRegistry ? 5 : 13, 8),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  width: 38,
                  height: 38,
                  decoration: BoxDecoration(
                    color: colors.goldPrimary.withAlpha(
                      context.isDark ? 24 : 16,
                    ),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: colors.goldPrimary.withAlpha(55)),
                  ),
                  child: Icon(icon, size: 19, color: colors.goldPrimary),
                ),
                const SizedBox(width: 11),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        group.title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: OutfitStyle.get(
                          fontSize: 14.5,
                          fontWeight: FontWeight.w800,
                          color: colors.textPrimary,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        subtitle,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: OutfitStyle.get(
                          fontSize: 11,
                          height: 1.35,
                          color: colors.textMuted,
                        ),
                      ),
                    ],
                  ),
                ),
                if (isRegistry) ...[
                  const SizedBox(width: 4),
                  IconButton(
                    icon: refreshing
                        ? SizedBox(
                            width: 14,
                            height: 14,
                            child: CircularProgressIndicator(
                              strokeWidth: 1.5,
                              color: colors.goldPrimary,
                            ),
                          )
                        : const Icon(Icons.refresh_rounded, size: 16),
                    tooltip: 'Refresh registry',
                    visualDensity: VisualDensity.compact,
                    onPressed: refreshing
                        ? null
                        : () => url == null ? null : _refreshRegistry(url),
                  ),
                  IconButton(
                    icon: const Icon(Icons.close_rounded, size: 16),
                    tooltip: 'Remove registry',
                    visualDensity: VisualDensity.compact,
                    onPressed: url == null
                        ? null
                        : () => _service.removeRegistry(url),
                  ),
                ],
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(13, 0, 13, 11),
            child: Wrap(
              spacing: 5,
              runSpacing: 5,
              children: [
                if (group.installed.isNotEmpty)
                  _StatPill(
                    icon: Icons.check_circle_outline,
                    label:
                        '${group.installed.length} installed '
                        '· ${group.installed.where((e) => e.enabled).length} active',
                    color: colors.live,
                  ),
                if (group.available.isNotEmpty)
                  _StatPill(
                    icon: Icons.download_outlined,
                    label: '${group.available.length} available',
                  ),
                for (final capability in group.capabilities)
                  _MetaPill(
                    icon: _capabilityIcon(capability),
                    label: _capabilityLabel(capability),
                  ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(13, 0, 13, 12),
            child: Container(
              padding: const EdgeInsets.only(left: 11),
              decoration: BoxDecoration(
                border: Border(
                  left: BorderSide(
                    color: colors.goldPrimary.withAlpha(
                      context.isDark ? 55 : 45,
                    ),
                    width: 1.5,
                  ),
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (group.installed.isNotEmpty) ...[
                    _childLabel(context, 'Installed'),
                    for (var i = 0; i < group.installed.length; i++) ...[
                      if (i > 0) const SizedBox(height: 8),
                      _installedCard(
                        context,
                        group.installed[i],
                        canRaise:
                            (installedIndex[group.installed[i].id] ?? 0) > 0,
                        canLower:
                            (installedIndex[group.installed[i].id] ?? 0) <
                            installedTotal - 1,
                        showSource: isDevice,
                      ),
                    ],
                  ],
                  if (group.available.isNotEmpty) ...[
                    if (group.installed.isNotEmpty) const SizedBox(height: 12),
                    _childLabel(
                      context,
                      isRegistry
                          ? 'Available from this registry'
                          : 'Available from this source',
                    ),
                    for (var i = 0; i < group.available.length; i++) ...[
                      if (i > 0) const SizedBox(height: 8),
                      _availableEntry(context, group.available[i]),
                    ],
                  ],
                  if (catalogMissing) ...[
                    if (group.installed.isNotEmpty) const SizedBox(height: 12),
                    _catalogNote(
                      context,
                      url,
                      refreshing,
                      hasInstalled: group.installed.isNotEmpty,
                    ),
                  ],
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _childLabel(BuildContext context, String label) {
    final colors = context.colors;
    return Padding(
      padding: const EdgeInsets.only(bottom: 7),
      child: Text(
        label,
        style: OutfitStyle.get(
          fontSize: 11,
          fontWeight: FontWeight.w700,
          letterSpacing: 0.1,
          color: colors.textSecondary,
        ),
      ),
    );
  }

  /// Empty catalog state, kept inside the registry it belongs to. The refresh
  /// action sits here because this is where the operator notices the gap.
  Widget _catalogNote(
    BuildContext context,
    String? url,
    bool refreshing, {
    required bool hasInstalled,
  }) {
    final colors = context.colors;
    return Container(
      padding: const EdgeInsets.fromLTRB(10, 8, 5, 8),
      decoration: BoxDecoration(
        color: colors.surfaceGlass.withAlpha(context.isDark ? 20 : 46),
        borderRadius: BorderRadius.circular(9),
        border: Border.all(color: colors.borderSubtle),
      ),
      child: Row(
        children: [
          Icon(
            Icons.inventory_2_outlined,
            size: 15,
            color: colors.textSecondary,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              hasInstalled
                  ? 'The catalog has not loaded. Refresh to check for newer '
                        'packages.'
                  : 'No packages listed yet. Refresh to load this catalog.',
              style: OutfitStyle.get(
                fontSize: 11.5,
                height: 1.35,
                color: colors.textSecondary,
              ),
            ),
          ),
          TextButton(
            onPressed: refreshing || url == null
                ? null
                : () => _refreshRegistry(url),
            style: TextButton.styleFrom(
              padding: const EdgeInsets.symmetric(horizontal: 7),
              minimumSize: const Size(0, 26),
              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
            ),
            child: Text(
              refreshing ? 'Refreshing…' : 'Refresh',
              style: OutfitStyle.get(
                fontSize: 11.5,
                fontWeight: FontWeight.w700,
                color: colors.primary,
              ),
            ),
          ),
        ],
      ),
    );
  }

  static IconData _capabilityIcon(ExtensionCapability capability) =>
      switch (capability) {
        ExtensionCapability.songProvider => Icons.library_music_outlined,
        ExtensionCapability.scriptureProvider => Icons.menu_book_outlined,
        ExtensionCapability.lyricsProvider => Icons.lyrics_outlined,
      };

  Widget _autoUpdateRow(BuildContext context) {
    final colors = context.colors;
    return Container(
      padding: const EdgeInsets.fromLTRB(11, 7, 5, 7),
      decoration: BoxDecoration(
        color: colors.surfaceGlass.withAlpha(context.isDark ? 22 : 52),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: colors.borderSubtle),
      ),
      child: Row(
        children: [
          Icon(Icons.sync_rounded, size: 16, color: colors.goldPrimary),
          const SizedBox(width: 9),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Automatic updates',
                  style: OutfitStyle.get(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w700,
                    color: colors.textPrimary,
                  ),
                ),
                const SizedBox(height: 1),
                Text(
                  'Download new songs at launch, in the background.',
                  style: OutfitStyle.get(
                    fontSize: 11.5,
                    color: colors.textSecondary,
                  ),
                ),
              ],
            ),
          ),
          Transform.scale(
            scale: 0.82,
            child: Switch(
              value: _service.autoUpdateExtensions,
              activeThumbColor: colors.goldPrimary,
              onChanged: (value) => _service.setAutoUpdateExtensions(value),
            ),
          ),
        ],
      ),
    );
  }

  Widget _updateBanner(BuildContext context) {
    final colors = context.colors;
    final applying = _service.isApplyingUpdates;
    final count = _service.updateCount;
    final title = applying
        ? 'Updating extension content'
        : '$count package update${count == 1 ? '' : 's'} available';
    return Container(
      padding: const EdgeInsets.fromLTRB(11, 9, 7, 9),
      decoration: BoxDecoration(
        color: colors.goldPrimary.withAlpha(context.isDark ? 16 : 10),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: colors.goldPrimary.withAlpha(60)),
      ),
      child: Row(
        children: [
          if (applying)
            SizedBox(
              width: 15,
              height: 15,
              child: CircularProgressIndicator(
                strokeWidth: 1.6,
                color: colors.goldPrimary,
              ),
            )
          else
            Icon(
              Icons.new_releases_outlined,
              size: 16,
              color: colors.goldPrimary,
            ),
          const SizedBox(width: 9),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: OutfitStyle.get(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w700,
                    color: colors.textPrimary,
                  ),
                ),
                const SizedBox(height: 1),
                Text(
                  applying
                      ? 'New songs download in the background. Keep working.'
                      : 'New songs and lyrics are added in place; no restart.',
                  style: OutfitStyle.get(
                    fontSize: 11.5,
                    color: colors.textSecondary,
                  ),
                ),
              ],
            ),
          ),
          if (!applying)
            TextButton(
              onPressed: _updateAll,
              style: TextButton.styleFrom(
                padding: const EdgeInsets.symmetric(horizontal: 7),
                minimumSize: const Size(0, 28),
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              ),
              child: Text(
                'Update all',
                style: OutfitStyle.get(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w700,
                  color: colors.primary,
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _emptyInstalled(BuildContext context) {
    final colors = context.colors;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 26),
      decoration: BoxDecoration(
        color: colors.surfaceVariant.withAlpha(context.isDark ? 38 : 80),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: colors.borderSubtle),
      ),
      child: Column(
        children: [
          Container(
            width: 48,
            height: 48,
            decoration: BoxDecoration(
              color: colors.goldPrimary.withAlpha(20),
              shape: BoxShape.circle,
              border: Border.all(color: colors.goldPrimary.withAlpha(60)),
            ),
            child: Icon(
              Icons.extension_outlined,
              size: 23,
              color: colors.goldPrimary,
            ),
          ),
          const SizedBox(height: 12),
          Text(
            'Your library is ready to grow',
            textAlign: TextAlign.center,
            style: OutfitStyle.get(
              fontSize: 14,
              fontWeight: FontWeight.w800,
              color: colors.textPrimary,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            'Add a package above to bring in songs, lyrics or a Bible '
            'translation.',
            textAlign: TextAlign.center,
            style: OutfitStyle.get(
              fontSize: 12.5,
              height: 1.4,
              color: colors.textSecondary,
            ),
          ),
          const SizedBox(height: 14),
          SizedBox(
            height: 36,
            child: GlassButton(
              label: 'Choose a file',
              fontSize: 12.5,
              icon: const Icon(Icons.upload_file_rounded, size: 15),
              onPressed: _installing ? null : _installFromFile,
            ),
          ),
        ],
      ),
    );
  }

  Widget _installedCard(
    BuildContext context,
    InstalledExtension extension, {
    required bool canRaise,
    required bool canLower,
    bool showSource = false,
  }) {
    final colors = context.colors;
    final description = extension.manifest.description.trim();
    final update = _service.updates[extension.id];
    final status = _service.syncStatus(extension.id);
    return Container(
      padding: const EdgeInsets.fromLTRB(14, 12, 8, 12),
      decoration: BoxDecoration(
        color: colors.surfaceVariant.withAlpha(context.isDark ? 36 : 78),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: extension.enabled
              ? colors.borderSubtle
              : colors.borderSubtle.withAlpha(120),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _extensionIcon(context, extension),
              const SizedBox(width: 11),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      extension.manifest.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: OutfitStyle.get(
                        fontSize: 14.5,
                        fontWeight: FontWeight.w800,
                        color: colors.textPrimary,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      'v${extension.manifest.version}'
                      '${extension.manifest.author.isEmpty ? '' : ' · ${extension.manifest.author}'}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: OutfitStyle.get(
                        fontSize: 12,
                        color: colors.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
              Transform.scale(
                scale: 0.86,
                child: Switch(
                  value: extension.enabled,
                  activeThumbColor: colors.goldPrimary,
                  onChanged: (value) =>
                      _service.setEnabled(extension.id, value),
                ),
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
                      _confirmUninstall(extension);
                  }
                },
                itemBuilder: (context) => [
                  PopupMenuItem(
                    value: _PackageAction.raise,
                    enabled: canRaise,
                    child: const Text('Move up'),
                  ),
                  PopupMenuItem(
                    value: _PackageAction.lower,
                    enabled: canLower,
                    child: const Text('Move down'),
                  ),
                  const PopupMenuDivider(),
                  const PopupMenuItem(
                    value: _PackageAction.uninstall,
                    child: Text('Uninstall'),
                  ),
                ],
              ),
            ],
          ),
          if (description.isNotEmpty) ...[
            const SizedBox(height: 8),
            Padding(
              padding: const EdgeInsets.only(right: 6),
              child: Text(
                description,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: OutfitStyle.get(
                  fontSize: 12.5,
                  height: 1.4,
                  color: colors.textSecondary,
                ),
              ),
            ),
          ],
          if (update != null && !status.isBusy) ...[
            const SizedBox(height: 9),
            Padding(
              padding: const EdgeInsets.only(right: 6),
              child: Container(
                padding: const EdgeInsets.fromLTRB(9, 4, 3, 4),
                decoration: BoxDecoration(
                  color: colors.goldPrimary.withAlpha(context.isDark ? 18 : 12),
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: colors.goldPrimary.withAlpha(60)),
                ),
                child: Row(
                  children: [
                    Icon(
                      Icons.new_releases_outlined,
                      size: 14,
                      color: colors.goldPrimary,
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        update.isNewerVersion
                            ? 'v${update.version} available'
                            : 'New content available',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: OutfitStyle.get(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: colors.textPrimary,
                        ),
                      ),
                    ),
                    TextButton(
                      onPressed: _service.isApplyingUpdates
                          ? null
                          : () => _updateOne(extension.id),
                      style: TextButton.styleFrom(
                        padding: const EdgeInsets.symmetric(horizontal: 7),
                        minimumSize: const Size(0, 26),
                        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      ),
                      child: Text(
                        _service.isApplyingUpdates ? 'Updating…' : 'Update',
                        style: OutfitStyle.get(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w700,
                          color: colors.primary,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
          _extensionLibraryOffer(colors, extension, status),
          const SizedBox(height: 9),
          Padding(
            padding: const EdgeInsets.only(right: 6),
            child: Wrap(
              spacing: 5,
              runSpacing: 5,
              children: [
                for (final capability in extension.manifest.capabilities)
                  _MetaPill(
                    icon: _capabilityIcon(capability),
                    label: _capabilityLabel(capability),
                  ),
                if (showSource)
                  _MetaPill(
                    icon: switch (extension.source.kind) {
                      ExtensionSourceKind.asset => Icons.inventory_2_outlined,
                      ExtensionSourceKind.file => Icons.description_outlined,
                      ExtensionSourceKind.url => Icons.link_rounded,
                    },
                    label: _sourceLabel(extension),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 10),
          Padding(
            padding: const EdgeInsets.only(right: 6),
            child: _status(context, extension),
          ),
        ],
      ),
    );
  }

  /// Lyric-only entries from this package that are not in the library yet.
  /// The Songs screen offers them too; this is the durable entry point after
  /// "Not now".
  Widget _extensionLibraryOffer(
    ChancelColors colors,
    InstalledExtension extension,
    ExtensionSyncStatus status,
  ) {
    return ValueListenableBuilder<List<ExtensionLibraryOffer>>(
      valueListenable: SongEngine.instance.extensionOffers,
      builder: (context, offers, _) {
        if (status.isBusy) return const SizedBox.shrink();
        ExtensionLibraryOffer? offer;
        for (final item in offers) {
          if (item.extensionId == extension.id) {
            offer = item;
            break;
          }
        }
        if (offer == null) return const SizedBox.shrink();
        final pending = offer;
        final count = pending.count == 1
            ? '1 new song'
            : '${pending.count} new songs';
        return Padding(
          padding: const EdgeInsets.only(top: 9, right: 6),
          child: Container(
            padding: const EdgeInsets.fromLTRB(9, 4, 3, 4),
            decoration: BoxDecoration(
              color: colors.primary.withAlpha(context.isDark ? 18 : 12),
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: colors.primary.withAlpha(60)),
            ),
            child: Row(
              children: [
                Icon(
                  Icons.playlist_add_rounded,
                  size: 14,
                  color: colors.primary,
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    '$count from this extension',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: OutfitStyle.get(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: colors.textPrimary,
                    ),
                  ),
                ),
                TextButton(
                  onPressed: () => unawaited(
                    SongEngine.instance.includeExtensionOffer(pending),
                  ),
                  style: TextButton.styleFrom(
                    padding: const EdgeInsets.symmetric(horizontal: 7),
                    minimumSize: const Size(0, 26),
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  ),
                  child: Text(
                    'Add to library',
                    style: OutfitStyle.get(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w700,
                      color: colors.primary,
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _extensionIcon(BuildContext context, InstalledExtension extension) {
    final colors = context.colors;
    final icon = switch (extension.manifest.capabilities) {
      [ExtensionCapability.songProvider] => Icons.library_music_outlined,
      [ExtensionCapability.scriptureProvider] => Icons.menu_book_outlined,
      [ExtensionCapability.lyricsProvider] => Icons.lyrics_outlined,
      _ => Icons.extension_outlined,
    };
    return Container(
      width: 38,
      height: 38,
      decoration: BoxDecoration(
        color: colors.goldPrimary.withAlpha(context.isDark ? 24 : 16),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: colors.goldPrimary.withAlpha(55)),
      ),
      child: Icon(icon, size: 19, color: colors.goldPrimary),
    );
  }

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
              style: OutfitStyle.get(
                fontSize: 12.5,
                color: colors.textSecondary,
              ),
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
            Row(
              children: [
                Icon(
                  Icons.downloading_rounded,
                  size: 14,
                  color: colors.goldPrimary,
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    total == null
                        ? 'Downloading · ${_size(status.received)}'
                        : 'Downloading · ${_size(status.received)} / '
                              '${_size(total)}',
                    style: OutfitStyle.get(
                      fontSize: 12.5,
                      color: colors.textSecondary,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            LinearProgressIndicator(
              value: fraction,
              minHeight: 4,
              borderRadius: BorderRadius.circular(2),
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
              style: OutfitStyle.get(
                fontSize: 12.5,
                color: colors.textSecondary,
              ),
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
                    ? 'Ready · ${status.detail}'
                    : 'Ready to use',
                style: OutfitStyle.get(fontSize: 12.5, color: colors.live),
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
                'Download failed — content not available yet.',
                style: OutfitStyle.get(
                  fontSize: 12.5,
                  color: colors.roseDanger,
                ),
              ),
            ),
            TextButton(
              onPressed: _retrying.contains(extension.id)
                  ? null
                  : () => _retry(extension.id),
              style: TextButton.styleFrom(
                padding: EdgeInsets.zero,
                minimumSize: const Size(0, 26),
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              ),
              child: Text(
                _retrying.contains(extension.id) ? 'Retrying…' : 'Retry',
                style: OutfitStyle.get(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w700,
                  color: colors.goldPrimary,
                ),
              ),
            ),
          ],
        );
    }
  }

  Widget _addRegistrySection(BuildContext context) {
    final colors = context.colors;
    return SettingsGroup(
      title: 'Add a registry',
      description:
          'A registry is a catalog of packages. Its packages appear under it '
          'in Sources once the catalog loads. Only add sources you trust.',
      child: LayoutBuilder(
        builder: (context, constraints) {
          final field = TextField(
            controller: _registryController,
            onSubmitted: (_) => _addRegistry(),
            style: OutfitStyle.get(fontSize: 13.5, color: colors.textPrimary),
            decoration: glassInputDecoration(
              context: context,
              hintText: 'https://github.com/owner/repo',
              prefixIcon: Icon(
                Icons.public_rounded,
                size: 16,
                color: colors.goldPrimary,
              ),
            ),
          );
          final button = SizedBox(
            height: 38,
            child: GlassButton(
              label: _addingRegistry ? 'Adding…' : 'Add registry',
              fontSize: 12.5,
              onPressed: _addingRegistry ? null : _addRegistry,
            ),
          );
          if (constraints.maxWidth < 540) {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                field,
                const SizedBox(height: 10),
                Align(alignment: Alignment.centerLeft, child: button),
              ],
            );
          }
          return Row(
            children: [
              Expanded(child: field),
              const SizedBox(width: 10),
              button,
            ],
          );
        },
      ),
    );
  }

  /// A catalog package that is not installed yet. It stays inside its registry
  /// card, with the same capability language as installed packages.
  Widget _availableEntry(BuildContext context, RegistryEntry entry) {
    final colors = context.colors;
    final installing = _installingEntries.contains(entry.url);
    final description = entry.manifest.description.trim();
    return Container(
      padding: const EdgeInsets.fromLTRB(11, 9, 6, 9),
      decoration: BoxDecoration(
        color: colors.surfaceGlass.withAlpha(context.isDark ? 18 : 44),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: colors.borderSubtle),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(top: 2),
            child: Icon(
              Icons.extension_outlined,
              size: 15,
              color: colors.textSecondary,
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  entry.manifest.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: OutfitStyle.get(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w700,
                    color: colors.textPrimary,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  'v${entry.manifest.version}'
                  '${entry.manifest.capabilities.isEmpty ? '' : ' · ${entry.manifest.capabilities.map(_capabilityLabel).join(' · ')}'}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: OutfitStyle.get(
                    fontSize: 10.5,
                    color: colors.textSecondary,
                  ),
                ),
                if (description.isNotEmpty) ...[
                  const SizedBox(height: 3),
                  Text(
                    description,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: OutfitStyle.get(
                      fontSize: 10.5,
                      height: 1.35,
                      color: colors.textMuted,
                    ),
                  ),
                ],
              ],
            ),
          ),
          if (entry.sha256.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 5, left: 4),
              child: Tooltip(
                message: 'Checksum verified from the registry',
                child: Icon(
                  Icons.verified_user_outlined,
                  size: 13,
                  color: colors.live.withAlpha(180),
                ),
              ),
            ),
          TextButton(
            onPressed: installing
                ? null
                : () => _installRegistryEntry(entry.url, entry.manifest.name),
            style: TextButton.styleFrom(
              padding: const EdgeInsets.symmetric(horizontal: 7),
              minimumSize: const Size(0, 28),
              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
            ),
            child: Text(
              installing ? 'Adding…' : 'Install',
              style: OutfitStyle.get(
                fontSize: 11.5,
                fontWeight: FontWeight.w700,
                color: colors.primary,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Small capability or source tag on an installed package card.
class _MetaPill extends StatelessWidget {
  final IconData icon;
  final String label;

  const _MetaPill({required this.icon, required this.label});

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
      decoration: BoxDecoration(
        color: colors.surfaceGlass.withAlpha(context.isDark ? 26 : 60),
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: colors.borderSubtle),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 11, color: colors.textSecondary),
          const SizedBox(width: 4),
          Text(
            label,
            style: OutfitStyle.get(
              fontSize: 10.5,
              fontWeight: FontWeight.w600,
              color: colors.textSecondary,
            ),
          ),
        ],
      ),
    );
  }
}

/// Small counted state on the installed section, e.g. "3 active".
class _StatPill extends StatelessWidget {
  final IconData icon;
  final String label;
  final Color? color;

  const _StatPill({required this.icon, required this.label, this.color});

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final tint = color ?? colors.textSecondary;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: tint.withAlpha(context.isDark ? 20 : 12),
        borderRadius: BorderRadius.circular(7),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 12, color: tint),
          const SizedBox(width: 5),
          Text(
            label,
            style: OutfitStyle.get(
              fontSize: 11,
              fontWeight: FontWeight.w700,
              color: tint,
            ),
          ),
        ],
      ),
    );
  }
}
