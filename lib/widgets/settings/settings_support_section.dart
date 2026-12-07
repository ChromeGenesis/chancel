import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../services/settings_service.dart';
import '../../services/theme_service.dart';
import '../glass_widgets.dart';
import 'settings_content.dart';
import 'settings_scroll_column.dart';

/// Support link and giving-display details.
///
/// These used to live at the very bottom of the Extensions pane, below the
/// install form, registries and the installed list. Putting them in their own
/// settings pane makes them reachable from the rail and from pane search —
/// the people who need the donation link were never scrolling that far.
class SettingsSupportSection extends StatefulWidget {
  const SettingsSupportSection({super.key});

  @override
  State<SettingsSupportSection> createState() => _SettingsSupportSectionState();
}

class _SettingsSupportSectionState extends State<SettingsSupportSection> {
  final _settings = SettingsService.instance;
  late final TextEditingController _support;
  late final TextEditingController _account;
  late final TextEditingController _name;
  late final TextEditingController _bank;

  @override
  void initState() {
    super.initState();
    _support = TextEditingController(text: _settings.supportUrl);
    _account = TextEditingController(text: _settings.givingAccountNumber);
    _name = TextEditingController(text: _settings.givingAccountName);
    _bank = TextEditingController(text: _settings.givingBankName);
  }

  @override
  void dispose() {
    _support.dispose();
    _account.dispose();
    _name.dispose();
    _bank.dispose();
    super.dispose();
  }

  Future<void> _openSupport() async {
    final url = Uri.tryParse(_settings.supportUrl);
    if (url == null || !(url.isScheme('http') || url.isScheme('https'))) {
      return;
    }
    await launchUrl(url, mode: LaunchMode.externalApplication);
  }

  Widget _field(
    BuildContext context,
    TextEditingController controller,
    String label,
    String hint,
  ) {
    final colors = context.colors;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: OutfitStyle.get(
            fontSize: 12,
            fontWeight: FontWeight.w600,
            color: colors.textSecondary,
          ),
        ),
        const SizedBox(height: 6),
        TextField(
          controller: controller,
          style: OutfitStyle.get(fontSize: 13, color: colors.textPrimary),
          decoration: glassInputDecoration(context: context, hintText: hint),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    return SettingsScrollColumn(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SettingsGroup(
            title: 'Support link',
            description:
                'Shown on the giving display so the congregation can support the ministry.',
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _field(context, _support, 'Support URL', 'https://…/donate'),
                const SizedBox(height: 14),
                Row(
                  children: [
                    SizedBox(
                      height: 38,
                      child: GlassButton(
                        label: 'Save link',
                        isPrimary: true,
                        onPressed: () => setState(
                          () => _settings.supportUrl = _support.text.trim(),
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    if (_settings.supportUrl.isNotEmpty)
                      SizedBox(
                        height: 38,
                        child: GlassButton(
                          label: 'Open support page',
                          onPressed: _openSupport,
                        ),
                      ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 20),
          SettingsGroup(
            title: 'Giving display',
            description:
                'Bank details rendered on the giving slide. Nothing is sent or stored online.',
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _field(context, _account, 'Account number', 'Account number'),
                const SizedBox(height: 12),
                _field(context, _name, 'Account name', 'Account name'),
                const SizedBox(height: 12),
                _field(context, _bank, 'Bank name', 'Bank name'),
                const SizedBox(height: 16),
                Align(
                  alignment: Alignment.centerLeft,
                  child: SizedBox(
                    height: 38,
                    child: GlassButton(
                      label: 'Save giving details',
                      isPrimary: true,
                      onPressed: () => setState(() {
                        _settings.givingAccountNumber = _account.text;
                        _settings.givingAccountName = _name.text;
                        _settings.givingBankName = _bank.text;
                      }),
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
}
