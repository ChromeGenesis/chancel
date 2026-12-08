import 'package:flutter/material.dart';

import '../../../models/models.dart';
import '../../../services/theme_service.dart';
import '../../../widgets/glass_widgets.dart';

class ServicePlanEditorModal extends StatefulWidget {
  final ServicePlan? initialPlan;
  final ValueChanged<ServicePlan> onSave;

  const ServicePlanEditorModal({
    super.key,
    this.initialPlan,
    required this.onSave,
  });

  static Future<void> show(
    BuildContext context, {
    ServicePlan? initialPlan,
    required ValueChanged<ServicePlan> onSave,
  }) {
    return showDialog(
      context: context,
      builder: (ctx) =>
          ServicePlanEditorModal(initialPlan: initialPlan, onSave: onSave),
    );
  }

  @override
  State<ServicePlanEditorModal> createState() => _ServicePlanEditorModalState();
}

class _ServicePlanEditorModalState extends State<ServicePlanEditorModal> {
  final TextEditingController _titleController = TextEditingController();
  final TextEditingController _themeController = TextEditingController();
  final TextEditingController _leaderController = TextEditingController();
  final TextEditingController _dateController = TextEditingController();

  @override
  void initState() {
    super.initState();
    final plan = widget.initialPlan;
    final now = DateTime.now();
    final defaultDate =
        '${now.year}-${now.month.toString().padLeft(2, '0')}-${now.day.toString().padLeft(2, '0')}';

    _titleController.text = plan?.title ?? 'Sunday Celebration Service';
    _themeController.text = plan?.theme ?? '';
    _leaderController.text = plan?.leader ?? '';
    _dateController.text = plan?.date.isNotEmpty == true
        ? plan!.date
        : defaultDate;
  }

  @override
  void dispose() {
    _titleController.dispose();
    _themeController.dispose();
    _leaderController.dispose();
    _dateController.dispose();
    super.dispose();
  }

  void _handleSave() {
    final title = _titleController.text.trim();
    if (title.isEmpty) {
      GlassSnackbar.show(
        context,
        type: SnackType.warning,
        title: 'Plan Title Required',
        message: 'Please enter a name for this service order plan.',
      );
      return;
    }

    final now = DateTime.now().millisecondsSinceEpoch;
    final existing = widget.initialPlan;

    final plan =
        (existing ??
                ServicePlan(
                  id: 'plan_$now',
                  title: title,
                  createdAtEpochMs: now,
                  updatedAtEpochMs: now,
                  items: const [],
                ))
            .copyWith(
              title: title,
              theme: _themeController.text.trim(),
              leader: _leaderController.text.trim(),
              date: _dateController.text.trim(),
              updatedAtEpochMs: now,
            );

    widget.onSave(plan);
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;

    return GlassModalShell(
      width: 480,
      maxHeight: 520,
      icon: Icon(
        widget.initialPlan == null
            ? Icons.add_to_photos_outlined
            : Icons.edit_calendar_outlined,
        color: colors.primary,
        size: 20,
      ),
      title: widget.initialPlan == null
          ? 'Create Service Plan'
          : 'Edit Plan Details',
      subtitle: 'Set service title, preaching theme, and date metadata',
      actions: [
        GlassButton(
          label: 'Cancel',
          onPressed: () => Navigator.of(context).pop(),
        ),
        const SizedBox(width: 8),
        GlassButton(
          label: widget.initialPlan == null ? 'Create Plan' : 'Save Details',
          isPrimary: true,
          icon: const Icon(Icons.check, size: 15),
          onPressed: _handleSave,
        ),
      ],
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          GlassInput(
            label: 'Service Plan Name',
            controller: _titleController,
            placeholder: 'e.g. Sunday Morning Worship, Midweek Service',
          ),
          const SizedBox(height: 12),
          GlassInput(
            label: 'Sermon Theme / Series (Optional)',
            controller: _themeController,
            placeholder: 'e.g. Faith Unshakable, Covenant Grace',
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                flex: 3,
                child: GlassInput(
                  label: 'Service Leader / Preacher',
                  controller: _leaderController,
                  placeholder: 'e.g. Pastor David',
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                flex: 2,
                child: GlassInput(
                  label: 'Service Date',
                  controller: _dateController,
                  placeholder: 'YYYY-MM-DD',
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
