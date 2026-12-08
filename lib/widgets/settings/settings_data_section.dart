import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:window_manager/window_manager.dart';

import '../../models/models.dart';
import '../../services/backup_service.dart';
import '../../services/plan_transfer_service.dart';
import '../../services/service_order_service.dart';
import '../../services/theme_service.dart';
import '../glass_widgets.dart';
import 'settings_content.dart';

/// Backup, restore and single-plan portability.
///
/// This pane deliberately treats data safety as a first-class workspace, not
/// a developer-only tool: one obvious backup action, one clearly-explained
/// restore, and plan transfer that never touches the whole library.
class SettingsDataSection extends StatefulWidget {
  const SettingsDataSection({super.key});

  @override
  State<SettingsDataSection> createState() => _SettingsDataSectionState();
}

class _SettingsDataSectionState extends State<SettingsDataSection> {
  final BackupService _backup = BackupService.instance;
  final ServiceOrderService _plans = ServiceOrderService.instance;

  String? _selectedPlanId;
  bool _hasPendingRestore = false;
  bool _loading = true;
  String _backupFolder = '';

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  Future<void> _load() async {
    await _backup.init();
    await _plans.init();
    final pending = await _backup.hasPendingRestore();
    final folder = await _backup.backupFolderPath;
    if (!mounted) return;
    setState(() {
      _hasPendingRestore = pending;
      _backupFolder = folder;
      _loading = false;
      _selectedPlanId ??=
          _plans.activePlan?.id ??
          (_plans.plans.isNotEmpty ? _plans.plans.first.id : null);
    });
  }

  ServicePlan? _selectedPlan() {
    if (_plans.plans.isEmpty) return null;
    return _plans.plans.firstWhere(
      (plan) => plan.id == _selectedPlanId,
      orElse: () => _plans.plans.first,
    );
  }

  Future<void> _backupNow() async {
    final info = await _backup.createBackup();
    if (!mounted) return;
    if (info != null) {
      GlassSnackbar.show(
        context,
        type: SnackType.success,
        title: 'Backup created',
        message: '${_formatBytes(info.sizeBytes)} · ${info.path}',
      );
    } else if (_backup.error != null) {
      GlassSnackbar.show(
        context,
        type: SnackType.error,
        title: 'Backup failed',
        message: _backup.error!,
      );
    }
  }

  Future<void> _restore() async {
    final info = await _backup.pickBackup();
    if (!mounted) return;
    if (info == null) {
      if (_backup.error != null) {
        GlassSnackbar.show(
          context,
          type: SnackType.error,
          title: 'Backup not readable',
          message: _backup.error!,
        );
      }
      return;
    }

    final confirmed = await showDialog<bool>(
      context: context,
      barrierColor: ChancelColors.modalBarrier,
      builder: (ctx) {
        final colors = ctx.colors;
        return AlertDialog(
          backgroundColor: colors.surface,
          surfaceTintColor: Colors.transparent,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(18),
            side: BorderSide(color: colors.borderGlass),
          ),
          titlePadding: const EdgeInsets.fromLTRB(22, 20, 22, 0),
          contentPadding: const EdgeInsets.fromLTRB(22, 14, 22, 0),
          actionsPadding: const EdgeInsets.fromLTRB(22, 10, 22, 18),
          title: Row(
            children: [
              Container(
                width: 34,
                height: 34,
                decoration: BoxDecoration(
                  color: colors.goldPrimary.withAlpha(24),
                  borderRadius: BorderRadius.circular(9),
                  border: Border.all(color: colors.goldPrimary.withAlpha(60)),
                ),
                child: Icon(
                  Icons.restore_rounded,
                  size: 18,
                  color: colors.goldPrimary,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  'Restore this backup?',
                  style: OutfitStyle.get(
                    fontSize: 17,
                    fontWeight: FontWeight.w800,
                    color: colors.textPrimary,
                  ),
                ),
              ),
            ],
          ),
          content: SizedBox(
            width: 460,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'This replaces the current library, plans, settings and '
                  'extensions.',
                  style: OutfitStyle.get(
                    fontSize: 12.5,
                    height: 1.45,
                    color: colors.textSecondary,
                  ),
                ),
                const SizedBox(height: 14),
                _InfoRow(
                  label: 'Created',
                  value: _formatDate(info.createdAt.toLocal()),
                ),
                _InfoRow(label: 'Size', value: _formatBytes(info.sizeBytes)),
                const _InfoRow(
                  label: 'Includes',
                  value:
                      'Songs, arrangements, plans, settings, extensions and '
                      'splash photos',
                ),
                const SizedBox(height: 10),
                SettingsNotice(
                  'A safety copy of the current data is made before anything '
                  'changes.',
                  color: colors.goldPrimary,
                ),
                Text(
                  'Media files are not included and stay in their original '
                  'folders.',
                  style: OutfitStyle.get(
                    fontSize: 12,
                    height: 1.4,
                    color: colors.textSecondary,
                  ),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(false),
              child: Text(
                'Cancel',
                style: OutfitStyle.get(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: colors.textSecondary,
                ),
              ),
            ),
            FilledButton(
              onPressed: () => Navigator.of(ctx).pop(true),
              style: FilledButton.styleFrom(
                backgroundColor: colors.roseDanger,
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(
                  horizontal: 18,
                  vertical: 12,
                ),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(10),
                ),
              ),
              child: Text(
                'Restore',
                style: OutfitStyle.get(
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                  color: Colors.white,
                ),
              ),
            ),
          ],
        );
      },
    );
    if (confirmed != true || !mounted) return;

    final staged = await _backup.stageRestore(info);
    if (!mounted) return;
    if (staged) {
      setState(() => _hasPendingRestore = true);
      GlassSnackbar.show(
        context,
        type: SnackType.success,
        title: 'Restore ready',
        message: 'Close Chancel and reopen it to finish.',
      );
    } else if (_backup.error != null) {
      GlassSnackbar.show(
        context,
        type: SnackType.error,
        title: 'Restore not prepared',
        message: _backup.error!,
      );
    }
  }

  Future<void> _cancelRestore() async {
    await _backup.cancelPendingRestore();
    if (mounted) setState(() => _hasPendingRestore = false);
  }

  Future<void> _exportPlan() async {
    final plan = _selectedPlan();
    if (plan == null) return;
    final file = await PlanTransferService.instance.exportPlan(plan);
    if (!mounted) return;
    if (file != null) {
      GlassSnackbar.show(
        context,
        type: SnackType.success,
        title: 'Plan exported',
        message: file.path,
      );
    }
  }

  Future<void> _importPlan() async {
    final plan = await PlanTransferService.instance.importPlan();
    if (!mounted) return;
    if (plan != null) {
      setState(() => _selectedPlanId = _plans.activePlan?.id);
      GlassSnackbar.show(
        context,
        type: SnackType.success,
        title: 'Plan imported',
        message: '${plan.title} was added to your plans.',
      );
    } else {
      GlassSnackbar.show(
        context,
        type: SnackType.error,
        title: 'Plan import failed',
        message: 'Choose a valid .chancelplan file.',
      );
    }
  }

  String _lastBackupDescription() {
    final at = _backup.lastBackupAt;
    if (at == null) return 'No backup yet.';
    final name = _backup.lastBackupPath?.split(Platform.pathSeparator).last;
    final stamp = _formatDate(at.toLocal());
    return name == null || name.isEmpty ? stamp : '$stamp · $name';
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) {
      return const Padding(
        padding: EdgeInsets.symmetric(vertical: 44),
        child: Center(
          child: SizedBox(
            width: 22,
            height: 22,
            child: CircularProgressIndicator(strokeWidth: 2),
          ),
        ),
      );
    }

    return ListenableBuilder(
      listenable: Listenable.merge([_backup, _plans]),
      builder: (context, _) {
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _backupGroup(context),
            const SizedBox(height: 28),
            _plansGroup(context),
            const SizedBox(height: 28),
            _automaticGroup(context),
            const SizedBox(height: 28),
            _restoreGroup(context),
          ],
        );
      },
    );
  }

  Widget _backupGroup(BuildContext context) {
    return SettingsGroup(
      title: 'Backup',
      description:
          'A local copy of the library, plans, settings and extensions. '
          'Media files stay in their original folders.',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SettingsRows(
            children: [
              SettingsRow(
                label: 'Back up now',
                description: 'Choose where to save a .chancelbackup file.',
                controlMaxWidth: 200,
                control: GlassButton(
                  label: _backup.isBusy ? 'Backing up…' : 'Back up now',
                  icon: const Icon(Icons.archive_outlined, size: 14),
                  isPrimary: true,
                  onPressed: _backup.isBusy ? null : _backupNow,
                ),
              ),
              SettingsRow(
                label: 'Last backup',
                description: _lastBackupDescription(),
                controlMaxWidth: 1,
                control: const SizedBox.shrink(),
              ),
            ],
          ),
          const SettingsHint(
            'Backups include songs, arrangements, service plans, settings, '
            'extensions and splash photos. Media files are not copied.',
          ),
        ],
      ),
    );
  }

  Widget _automaticGroup(BuildContext context) {
    return SettingsGroup(
      title: 'Automatic backups',
      description:
          'Keep a daily copy inside the app data folder. The last five are '
          'kept.',
      child: SettingsRows(
        children: [
          SettingsRow(
            label: 'Daily automatic backup',
            description:
                'Runs once when Chancel starts, if the last one is over '
                '20 hours old.',
            controlMaxWidth: 80,
            control: Switch(
              value: _backup.autoBackupEnabled,
              activeThumbColor: context.colors.goldPrimary,
              onChanged: _backup.setAutoBackupEnabled,
            ),
          ),
          SettingsRow(
            label: 'Backups folder',
            description: _backupFolder,
            controlMaxWidth: 120,
            control: GlassButton(
              label: 'Open',
              icon: const Icon(Icons.folder_open_outlined, size: 14),
              onPressed: _backup.openBackupsFolder,
            ),
          ),
        ],
      ),
    );
  }

  Widget _restoreGroup(BuildContext context) {
    return SettingsGroup(
      title: 'Restore',
      description:
          'Replaces the current library, plans, settings and extensions. '
          'A safety copy is made before anything changes.',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (_hasPendingRestore) ...[
            SettingsNotice(
              'A restore is ready. Close Chancel and reopen it to finish.',
              color: context.colors.goldPrimary,
            ),
            Row(
              children: [
                GlassButton(
                  label: 'Close Chancel',
                  isPrimary: true,
                  onPressed: () => windowManager.close(),
                ),
                const SizedBox(width: 8),
                GlassButton(label: 'Cancel restore', onPressed: _cancelRestore),
              ],
            ),
            const SizedBox(height: 18),
          ],
          SettingsRows(
            children: [
              SettingsRow(
                label: 'Restore from backup',
                description:
                    'Choose a .chancelbackup file. You will see its date and '
                    'size before anything changes.',
                controlMaxWidth: 200,
                control: GlassButton(
                  label: 'Choose backup',
                  icon: const Icon(Icons.restore_rounded, size: 14),
                  onPressed: _backup.isBusy ? null : _restore,
                ),
              ),
            ],
          ),
          if (_backup.preRestorePath != null)
            SettingsHint(
              'Previous state safety copy: ${_backup.preRestorePath}',
            ),
        ],
      ),
    );
  }

  Widget _plansGroup(BuildContext context) {
    final plan = _selectedPlan();
    return SettingsGroup(
      title: 'Service plans',
      description: 'Share a run sheet without copying the whole library.',
      child: _plans.plans.isEmpty
          ? const SettingsHint('No service plans yet.')
          : SettingsRows(
              children: [
                SettingsRow(
                  label: 'Plan',
                  control: GlassSelect<String>(
                    value: plan?.id ?? _plans.plans.first.id,
                    items: _plans.plans
                        .map(
                          (item) => GlassSelectItem(
                            value: item.id,
                            label: item.date.isEmpty
                                ? item.title
                                : '${item.title} · ${item.date}',
                          ),
                        )
                        .toList(),
                    onChanged: (value) {
                      if (value != null) {
                        setState(() => _selectedPlanId = value);
                      }
                    },
                  ),
                ),
                SettingsRow(
                  label: 'Export selected plan',
                  description:
                      'Save the selected plan as a .chancelplan file for '
                      'another machine.',
                  controlMaxWidth: 160,
                  control: GlassButton(
                    label: 'Export',
                    icon: const Icon(Icons.ios_share_rounded, size: 14),
                    onPressed: plan == null ? null : _exportPlan,
                  ),
                ),
                SettingsRow(
                  label: 'Import a plan',
                  description:
                      'Open a .chancelplan file prepared elsewhere. It is '
                      'added as a new plan.',
                  controlMaxWidth: 160,
                  control: GlassButton(
                    label: 'Import',
                    icon: const Icon(Icons.file_open_outlined, size: 14),
                    onPressed: _importPlan,
                  ),
                ),
              ],
            ),
    );
  }

  String _formatDate(DateTime date) {
    return '${date.year}-${_two(date.month)}-${_two(date.day)} '
        '${_two(date.hour)}:${_two(date.minute)}';
  }

  String _two(int value) => value.toString().padLeft(2, '0');

  String _formatBytes(int bytes) {
    if (bytes < 1024) return '$bytes B';
    if (bytes < 1024 * 1024) {
      return '${(bytes / 1024).toStringAsFixed(0)} KB';
    }
    return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
  }
}

class _InfoRow extends StatelessWidget {
  final String label;
  final String value;

  const _InfoRow({required this.label, required this.value});

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 82,
            child: Text(
              label,
              style: OutfitStyle.get(
                fontSize: 12,
                fontWeight: FontWeight.w700,
                color: colors.textSecondary,
              ),
            ),
          ),
          Expanded(
            child: Text(
              value,
              style: OutfitStyle.get(
                fontSize: 12.5,
                height: 1.4,
                color: colors.textPrimary,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
