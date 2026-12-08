import 'dart:convert';
import 'dart:io';

import 'package:file_selector/file_selector.dart';

import 'logger.dart';
import 'song_engine.dart';

/// One exported CCLI usage row.
///
/// The app stores a live usage tally in `song_usage` (count + last firing).
/// CCLI's own import formats accept a date, title, author and song number, so
/// the export maps the tally to one row per song with the latest date.
class CcliReportEntry {
  final String title;
  final String author;
  final String ccli;
  final int uses;
  final DateTime lastUsed;

  const CcliReportEntry({
    required this.title,
    required this.author,
    required this.ccli,
    required this.uses,
    required this.lastUsed,
  });
}

enum CcliReportFormat {
  json('json'),
  csv('csv'),
  xml('xml');

  const CcliReportFormat(this.extension);
  final String extension;
}

/// Builds and writes CCLI usage reports from Chancel's local song history.
class CcliReportService {
  static final CcliReportService instance = CcliReportService._();
  CcliReportService._();

  List<CcliReportEntry> buildEntries() {
    final entries = <CcliReportEntry>[];
    for (final usage in SongEngine.instance.usageCounts.entries) {
      if (usage.value.count <= 0) continue;
      final song = SongEngine.instance.getSongById(usage.key);
      if (song == null) continue;
      entries.add(
        CcliReportEntry(
          title: song.title,
          author: song.artist,
          ccli: song.ccli,
          uses: usage.value.count,
          lastUsed: DateTime.fromMillisecondsSinceEpoch(usage.value.lastUsed),
        ),
      );
    }
    entries.sort((a, b) => b.lastUsed.compareTo(a.lastUsed));
    return entries;
  }

  /// Pure renderer so tests can check escaping without touching the library.
  String render(
    List<CcliReportEntry> entries,
    CcliReportFormat format, {
    DateTime? generatedAt,
  }) {
    final generated = (generatedAt ?? DateTime.now()).toUtc().toIso8601String();
    switch (format) {
      case CcliReportFormat.json:
        return const JsonEncoder.withIndent('  ').convert({
          'generatedAt': generated,
          'source': 'Chancel',
          'entries': [
            for (final e in entries)
              {
                'title': e.title,
                'author': e.author,
                'ccli': e.ccli,
                'uses': e.uses,
                'lastUsedAt': e.lastUsed.toUtc().toIso8601String(),
              },
          ],
        });
      case CcliReportFormat.csv:
        final buffer = StringBuffer('Title,Author,CCLI,Uses,Last Used (UTC)\n');
        for (final e in entries) {
          buffer.writeln(
            [
              e.title,
              e.author,
              e.ccli,
              e.uses.toString(),
              e.lastUsed.toUtc().toIso8601String(),
            ].map(_csvField).join(','),
          );
        }
        return buffer.toString();
      case CcliReportFormat.xml:
        final buffer = StringBuffer(
          '<?xml version="1.0" encoding="UTF-8"?>\n'
          '<ccliUsage source="Chancel" generatedAt="${_xml(generated)}">\n',
        );
        for (final e in entries) {
          buffer.writeln(
            '  <song title="${_xml(e.title)}" author="${_xml(e.author)}" '
            'ccli="${_xml(e.ccli)}" uses="${e.uses}" '
            'lastUsedAt="${_xml(e.lastUsed.toUtc().toIso8601String())}" />',
          );
        }
        buffer.writeln('</ccliUsage>');
        return buffer.toString();
    }
  }

  /// Writes the report to a user-chosen path. Returns null on cancel.
  Future<File?> export(CcliReportFormat format) async {
    try {
      final location = await getSaveLocation(
        acceptedTypeGroups: [
          XTypeGroup(
            label: '${format.name.toUpperCase()} report',
            extensions: [format.extension],
          ),
        ],
        suggestedName: 'chancel-ccli-usage.${format.extension}',
      );
      if (location == null) return null;
      final file = File(location.path);
      await file.writeAsString(render(buildEntries(), format));
      return file;
    } catch (e) {
      Logger.error('CCLI export failed: $e');
      return null;
    }
  }

  static String _csvField(String value) {
    final needsQuotes =
        value.contains(',') || value.contains('"') || value.contains('\n');
    final escaped = value.replaceAll('"', '""');
    return needsQuotes ? '"$escaped"' : escaped;
  }

  static String _xml(String value) => value
      .replaceAll('&', '&amp;')
      .replaceAll('<', '&lt;')
      .replaceAll('>', '&gt;')
      .replaceAll('"', '&quot;')
      .replaceAll("'", '&apos;');
}
