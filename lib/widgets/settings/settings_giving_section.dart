import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../services/theme_service.dart';
import '../glass_widgets.dart';
import '../shared/giving_qr.dart';
import 'settings_content.dart';

/// The church's giving link and a live preview of the giving slide.
///
/// This is the congregation's tithes and offerings page, not a way to donate
/// to Chancel or its developer. The church keeps using whatever giving page it
/// already has (Flutterwave, Paystack, Stripe, Tithe.ly, its own website), and
/// the slide turns that link into a QR code. No bank details or provider
/// logins are collected or stored.
class SettingsGivingSection extends StatelessWidget {
  final TextEditingController urlController;

  const SettingsGivingSection({super.key, required this.urlController});

  Future<void> _openGivingPage(BuildContext context, String raw) async {
    final url = Uri.tryParse(GivingQr.normalize(raw));
    if (url == null || !(url.isScheme('http') || url.isScheme('https'))) {
      GlassSnackbar.show(
        context,
        type: SnackType.error,
        title: 'Check the church giving link',
        message: 'Use a full web address, for example https://church.org/give.',
      );
      return;
    }
    await launchUrl(url, mode: LaunchMode.externalApplication);
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;

    final linkGroup = SettingsGroup(
      title: 'Church giving page',
      description:
          'The page your congregation uses for tithes and offerings. The '
          'slide turns it into a QR code. This is your church\'s page — not '
          'a donation link for Chancel or its developer.',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SettingsField(
            label: 'Church giving link',
            description:
                'Flutterwave, Paystack, Stripe, Tithe.ly, or your church '
                'website.',
            maxWidth: double.infinity,
            child: TextField(
              controller: urlController,
              style: OutfitStyle.get(fontSize: 14, color: colors.textPrimary),
              decoration: glassInputDecoration(
                context: context,
                hintText: 'https://your-church.org/give',
                prefixIcon: Icon(
                  Icons.link_rounded,
                  size: 17,
                  color: colors.goldPrimary,
                ),
              ),
            ),
          ),
          ValueListenableBuilder<TextEditingValue>(
            valueListenable: urlController,
            builder: (context, value, _) {
              final raw = value.text.trim();
              final valid = GivingQr.canEncode(raw);
              final incomplete = raw.isNotEmpty && !valid;
              return Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SizedBox(
                    height: 38,
                    child: GlassButton(
                      label: 'Open church page',
                      fontSize: 13,
                      icon: const Icon(Icons.open_in_new, size: 15),
                      onPressed: valid
                          ? () => _openGivingPage(context, raw)
                          : null,
                    ),
                  ),
                  if (incomplete)
                    Padding(
                      padding: const EdgeInsets.only(top: 7),
                      child: Text(
                        'That link is not complete yet. Try '
                        'https://your-church.org/give.',
                        style: OutfitStyle.get(
                          fontSize: 13,
                          height: 1.35,
                          color: colors.roseDanger,
                        ),
                      ),
                    ),
                ],
              );
            },
          ),
          const SettingsHint(
            'Only the link is saved — no bank details or provider logins. '
            'The slide shows this page to your congregation.',
          ),
        ],
      ),
    );

    final preview = SettingsGroup(
      title: 'Church giving slide',
      description: 'What the congregation sees during the offering.',
      child: ValueListenableBuilder<TextEditingValue>(
        valueListenable: urlController,
        builder: (context, value, _) {
          final raw = value.text.trim();
          final valid = GivingQr.canEncode(raw);
          return Container(
            constraints: const BoxConstraints(minHeight: 286),
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                colors: [GivingPalette.navyCard, GivingPalette.navyDeep],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(
                color: GivingPalette.gold.withAlpha(150),
                width: 1.4,
              ),
            ),
            child: Center(
              child: valid
                  ? Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          'SCAN TO GIVE',
                          style: OutfitStyle.get(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w800,
                            letterSpacing: 2.4,
                            color: GivingPalette.goldLight,
                          ),
                        ),
                        const SizedBox(height: 14),
                        GivingQr(
                          data: raw,
                          size: 140,
                          padding: 10,
                          borderRadius: 10,
                        ),
                        const SizedBox(height: 14),
                        Text(
                          givingLinkLabel(raw),
                          textAlign: TextAlign.center,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: OutfitStyle.get(
                            fontSize: 13.5,
                            fontWeight: FontWeight.w700,
                            color: GivingPalette.goldLight,
                          ),
                        ),
                      ],
                    )
                  : Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Container(
                          width: 72,
                          height: 72,
                          decoration: BoxDecoration(
                            color: GivingPalette.gold.withAlpha(26),
                            shape: BoxShape.circle,
                            border: Border.all(
                              color: GivingPalette.gold.withAlpha(80),
                            ),
                          ),
                          child: Icon(
                            Icons.qr_code_2_rounded,
                            size: 38,
                            color: GivingPalette.goldLight,
                          ),
                        ),
                        const SizedBox(height: 14),
                        Text(
                          raw.isEmpty
                              ? 'Add your church giving link to create the QR '
                                    'code.'
                              : 'This link needs a little more before it can '
                                    'become a QR code.',
                          textAlign: TextAlign.center,
                          style: OutfitStyle.get(
                            fontSize: 13,
                            height: 1.4,
                            color: GivingPalette.slate,
                          ),
                        ),
                      ],
                    ),
            ),
          );
        },
      ),
    );

    return SettingsColumns(left: linkGroup, right: preview);
  }
}
