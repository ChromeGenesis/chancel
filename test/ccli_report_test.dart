import 'dart:convert';

import 'package:chancel/services/ccli_report_service.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final when = DateTime.utc(2026, 12, 8, 10, 42);

  List<CcliReportEntry> sample() => [
    CcliReportEntry(
      title: 'Amazing Grace, "New"',
      author: 'John Newton & others',
      ccli: '25321',
      uses: 3,
      lastUsed: when,
    ),
  ];

  test('JSON carries the CCLI number and usage tally', () {
    final text = CcliReportService.instance.render(
      sample(),
      CcliReportFormat.json,
      generatedAt: when,
    );
    final data = json.decode(text) as Map<String, dynamic>;
    final row = (data['entries'] as List).single as Map<String, dynamic>;

    expect(row['ccli'], '25321');
    expect(row['uses'], 3);
    expect(row['lastUsedAt'], when.toIso8601String());
  });

  test('CSV quotes commas and embedded quotes', () {
    final text = CcliReportService.instance.render(
      sample(),
      CcliReportFormat.csv,
      generatedAt: when,
    );

    expect(text, contains('"Amazing Grace, ""New"""'));
    expect(text, contains('John Newton & others'));
  });

  test('XML escapes markup in metadata', () {
    final text = CcliReportService.instance.render(
      sample(),
      CcliReportFormat.xml,
      generatedAt: when,
    );

    expect(text, contains('&quot;New&quot;'));
    expect(text, contains('&amp;'));
  });
}
