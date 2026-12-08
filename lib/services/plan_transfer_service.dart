import 'dart:convert';
import 'dart:io';

import 'package:file_selector/file_selector.dart';

import '../models/models.dart';
import 'logger.dart';
import 'service_order_service.dart';

/// Export/import of a single service plan as a portable JSON file.
///
/// This is deliberately not the full backup: a worship leader can prepare a
/// run sheet on another machine and bring only that plan in, without touching
/// the local song library or settings.
class PlanTransferService {
  static final PlanTransferService instance = PlanTransferService._();
  PlanTransferService._();

  static const String _format = 'chancel-plan';
  static const int _version = 1;

  static String encode(ServicePlan plan) {
    return const JsonEncoder.withIndent('  ').convert({
      'format': _format,
      'version': _version,
      'exportedAt': DateTime.now().toUtc().toIso8601String(),
      'plan': plan.toJson(),
    });
  }

  static ServicePlan? decode(String raw) {
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! Map<String, dynamic>) return null;
      if (decoded['format'] != _format || decoded['version'] != _version) {
        return null;
      }
      final planJson = decoded['plan'];
      if (planJson is! Map<String, dynamic>) return null;
      final plan = ServicePlan.fromJson(planJson);
      if (plan.title.trim().isEmpty) return null;
      return plan;
    } catch (_) {
      return null;
    }
  }

  Future<File?> exportPlan(ServicePlan plan) async {
    try {
      final location = await getSaveLocation(
        acceptedTypeGroups: const [
          XTypeGroup(label: 'Chancel plan', extensions: ['chancelplan']),
        ],
        suggestedName: 'chancel-plan-${_slug(plan.title)}.chancelplan',
      );
      if (location == null) return null;
      final file = File(location.path);
      await file.writeAsString(encode(plan));
      return file;
    } catch (e) {
      Logger.error('Plan export failed: $e');
      return null;
    }
  }

  Future<ServicePlan?> importPlan() async {
    try {
      final file = await openFile(
        acceptedTypeGroups: const [
          XTypeGroup(
            label: 'Chancel plan',
            extensions: ['chancelplan', 'json'],
          ),
        ],
      );
      if (file == null) return null;
      final plan = decode(await File(file.path).readAsString());
      if (plan == null) return null;
      await ServiceOrderService.instance.importPlan(plan);
      return ServiceOrderService.instance.activePlan;
    } catch (e) {
      Logger.error('Plan import failed: $e');
      return null;
    }
  }

  static String _slug(String value) {
    final slug = value
        .toLowerCase()
        .replaceAll(RegExp(r'[^a-z0-9]+'), '-')
        .replaceAll(RegExp(r'^-+|-+$'), '');
    return slug.isEmpty ? 'service' : slug;
  }
}
