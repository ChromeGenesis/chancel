import 'package:flutter/material.dart';

import '../../../../services/bible_engine.dart';
import '../../../../services/theme_service.dart';
import '../../../../widgets/glass_widgets.dart';

class ScriptureCuePicker extends StatefulWidget {
  final String selectedScriptureRef;
  final String selectedTranslation;
  final ValueChanged<String> onRefChanged;
  final ValueChanged<String> onTranslationChanged;
  final void Function(String ref, String subtitle) onPresetSelected;

  const ScriptureCuePicker({
    super.key,
    required this.selectedScriptureRef,
    required this.selectedTranslation,
    required this.onRefChanged,
    required this.onTranslationChanged,
    required this.onPresetSelected,
  });

  static const List<String> samples = [
    'John 3:16-18',
    'Psalm 23',
    'Hebrews 11:1-6',
    'Romans 8:28-39',
    'Isaiah 40:28-31',
    'Matthew 28:18-20',
  ];

  @override
  State<ScriptureCuePicker> createState() => _ScriptureCuePickerState();
}

class _ScriptureCuePickerState extends State<ScriptureCuePicker> {
  late final TextEditingController _refController;

  @override
  void initState() {
    super.initState();
    _refController = TextEditingController(text: widget.selectedScriptureRef);
  }

  @override
  void didUpdateWidget(covariant ScriptureCuePicker oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.selectedScriptureRef != widget.selectedScriptureRef &&
        _refController.text != widget.selectedScriptureRef) {
      _refController.text = widget.selectedScriptureRef;
    }
  }

  @override
  void dispose() {
    _refController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Quick Bible Reference Selector',
          style: OutfitStyle.get(
            fontSize: 12,
            fontWeight: FontWeight.bold,
            color: colors.foreground,
          ),
        ),
        const SizedBox(height: 8),
        Row(
          children: [
            Expanded(
              child: GlassInput(
                label: 'Passage Reference',
                controller: _refController,
                placeholder: 'e.g. John 3:16, Psalm 23, Romans 8:28',
                onChanged: (val) {
                  widget.onRefChanged(val);
                },
              ),
            ),
            const SizedBox(width: 10),
            SizedBox(
              width: 110,
              child: GlassSelect<String>(
                label: 'Version',
                value: BibleEngine.displayTranslationCode(
                  widget.selectedTranslation,
                ),
                items: const [
                  GlassSelectItem(value: 'KJV', label: 'KJV'),
                  GlassSelectItem(value: 'NKJV', label: 'NKJV'),
                  GlassSelectItem(value: 'NIV', label: 'NIV'),
                  GlassSelectItem(value: 'ESV', label: 'ESV'),
                  GlassSelectItem(value: 'AMP', label: 'AMP'),
                  GlassSelectItem(value: 'NLT', label: 'NLT'),
                ],
                onChanged: (val) {
                  if (val != null) widget.onTranslationChanged(val);
                },
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        Wrap(
          spacing: 6,
          runSpacing: 6,
          children: ScriptureCuePicker.samples.map((sample) {
            final isChosen = widget.selectedScriptureRef == sample;
            return GlassChip(
              label: sample,
              isSelected: isChosen,
              onTap: () {
                _refController.text = sample;
                widget.onPresetSelected(
                  sample,
                  'Congregational Reading (${widget.selectedTranslation})',
                );
              },
            );
          }).toList(),
        ),
      ],
    );
  }
}
