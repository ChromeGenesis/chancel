import 'package:flutter/material.dart';

import '../../services/media_engine.dart';
import '../../services/media_import_service.dart';
import '../../services/theme_service.dart';
import '../glass_widgets.dart';

/// Live progress for a bulk import, shown while it runs and for one summary
/// beat afterwards so "12 skipped — already in the library" is visible.
class MediaImportProgressStrip extends StatefulWidget {
  const MediaImportProgressStrip({super.key});

  @override
  State<MediaImportProgressStrip> createState() =>
      _MediaImportProgressStripState();
}

class _MediaImportProgressStripState extends State<MediaImportProgressStrip> {
  final MediaImportService _import = MediaImportService.instance;

  @override
  void initState() {
    super.initState();
    _import.addListener(_onChanged);
  }

  @override
  void dispose() {
    _import.removeListener(_onChanged);
    super.dispose();
  }

  void _onChanged() {
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;

    if (!_import.isImporting) {
      // Finished summary: only worth a line when something was skipped or
      // failed — a clean import needs no announcement.
      if (_import.processed == 0 || _import.total == 0) {
        return const SizedBox.shrink();
      }
      if (_import.duplicates == 0 && _import.failed == 0) {
        return const SizedBox.shrink();
      }
      final parts = <String>[
        if (_import.duplicates > 0) '${_import.duplicates} already in library',
        if (_import.failed > 0) '${_import.failed} could not be read',
      ];
      return Container(
        margin: const EdgeInsets.only(bottom: 10),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        decoration: BoxDecoration(
          color: colors.surfaceVariant.withAlpha(context.isDark ? 120 : 160),
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: colors.borderSubtle),
        ),
        child: Row(
          children: [
            Icon(
              Icons.info_outline_rounded,
              size: 14,
              color: colors.textSecondary,
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                'Imported ${_import.imported} of ${_import.total} · '
                '${parts.join(' · ')}',
                style: OutfitStyle.get(
                  fontSize: 11.5,
                  color: colors.textSecondary,
                ),
              ),
            ),
          ],
        ),
      );
    }

    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: colors.primary.withAlpha(context.isDark ? 30 : 22),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: colors.primary.withAlpha(90)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              SizedBox(
                width: 12,
                height: 12,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  value: _import.progress,
                  color: colors.primary,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Importing ${_import.processed} of ${_import.total} · '
                  '${_import.currentName}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: OutfitStyle.get(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w600,
                    color: colors.textPrimary,
                  ),
                ),
              ),
              if (_import.duplicates > 0)
                Text(
                  '${_import.duplicates} skipped',
                  style: OutfitStyle.get(
                    fontSize: 11,
                    color: colors.textSecondary,
                  ),
                ),
            ],
          ),
          const SizedBox(height: 8),
          ClipRRect(
            borderRadius: BorderRadius.circular(4),
            child: LinearProgressIndicator(
              value: _import.progress,
              minHeight: 4,
              backgroundColor: colors.borderSubtle,
              color: colors.primary,
            ),
          ),
        ],
      ),
    );
  }
}

/// "3 library files are missing" strip with a rescan, shown wherever the media
/// grids live. A dead card is a service-time surprise; this says it up front.
class MediaMissingFilesBanner extends StatefulWidget {
  const MediaMissingFilesBanner({super.key});

  @override
  State<MediaMissingFilesBanner> createState() =>
      _MediaMissingFilesBannerState();
}

class _MediaMissingFilesBannerState extends State<MediaMissingFilesBanner> {
  final MediaEngine _engine = MediaEngine.instance;

  @override
  void initState() {
    super.initState();
    _engine.addListener(_onChanged);
    // The library may have been open while a drive was unplugged; re-check on
    // open rather than trusting the last scan.
    _engine.verifyFiles();
  }

  @override
  void dispose() {
    _engine.removeListener(_onChanged);
    super.dispose();
  }

  void _onChanged() {
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final missing = _engine.missingPaths.length;
    if (missing == 0) return const SizedBox.shrink();

    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: colors.roseDanger.withAlpha(context.isDark ? 26 : 18),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: colors.roseDanger.withAlpha(110)),
      ),
      child: Row(
        children: [
          Icon(Icons.link_off_rounded, size: 14, color: colors.roseDanger),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              '$missing library ${missing == 1 ? 'file is' : 'files are'} '
              'missing from disk · filter by Missing to relink',
              style: OutfitStyle.get(
                fontSize: 11.5,
                color: colors.textPrimary,
              ),
            ),
          ),
          GlassButton(
            label: _engine.isVerifyingFiles ? 'Rescanning…' : 'Rescan',
            fontSize: 11,
            onPressed: _engine.isVerifyingFiles
                ? null
                : () => _engine.verifyFiles(),
          ),
        ],
      ),
    );
  }
}
