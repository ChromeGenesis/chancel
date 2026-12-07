import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../models/giving_models.dart';
import '../../services/theme_service.dart';
import '../glass_widgets.dart';
import '../shared/giving_qr.dart';
import 'settings_content.dart';

/// The church's giving details and a live preview of the giving slide.
///
/// Three methods are supported, one at a time: a bank transfer (the default,
/// with NUBAN, US ACH and international IBAN formats), a giving page rendered
/// as a QR code, and a crypto wallet with its network. This is the
/// congregation's tithes and offerings — not a way to donate to Chancel or its
/// developer. No provider login or payment credential is collected, and
/// nothing here is sent anywhere by the app.
class SettingsGivingSection extends StatelessWidget {
  final GivingMethod method;
  final BankRegion bankRegion;
  final TextEditingController bankNameController;
  final TextEditingController accountNameController;
  final TextEditingController accountNumberController;
  final TextEditingController routingNumberController;
  final TextEditingController ibanController;
  final TextEditingController swiftController;
  final TextEditingController urlController;
  final TextEditingController cryptoAddressController;
  final String cryptoAsset;
  final String cryptoNetwork;
  final ValueChanged<GivingMethod> onMethodChanged;
  final ValueChanged<BankRegion> onBankRegionChanged;
  final ValueChanged<String> onCryptoAssetChanged;
  final ValueChanged<String> onCryptoNetworkChanged;

  const SettingsGivingSection({
    super.key,
    required this.method,
    required this.bankRegion,
    required this.bankNameController,
    required this.accountNameController,
    required this.accountNumberController,
    required this.routingNumberController,
    required this.ibanController,
    required this.swiftController,
    required this.urlController,
    required this.cryptoAddressController,
    required this.cryptoAsset,
    required this.cryptoNetwork,
    required this.onMethodChanged,
    required this.onBankRegionChanged,
    required this.onCryptoAssetChanged,
    required this.onCryptoNetworkChanged,
  });

  GivingDetails get _draft => GivingDetails(
    method: method,
    bankRegion: bankRegion,
    bankName: bankNameController.text,
    accountName: accountNameController.text,
    accountNumber: accountNumberController.text,
    routingNumber: routingNumberController.text,
    iban: ibanController.text,
    swiftCode: swiftController.text,
    link: urlController.text,
    cryptoAsset: cryptoAsset,
    cryptoNetwork: cryptoNetwork,
    cryptoAddress: cryptoAddressController.text,
  );

  Future<void> _openGivingPage(BuildContext context, String raw) async {
    final url = Uri.tryParse(GivingDetails.normalizeLink(raw));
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
    final draft = _draft;

    final methodGroup = SettingsGroup(
      title: 'How your church receives giving',
      description: 'Pick one method. The slide shows only that.',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: _MethodTile(
                  icon: Icons.account_balance_outlined,
                  title: 'Bank transfer',
                  caption: 'NGN · USD · IBAN',
                  selected: method == GivingMethod.bank,
                  onTap: () => onMethodChanged(GivingMethod.bank),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _MethodTile(
                  icon: Icons.qr_code_2_rounded,
                  title: 'QR code',
                  caption: 'Giving page',
                  selected: method == GivingMethod.link,
                  onTap: () => onMethodChanged(GivingMethod.link),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _MethodTile(
                  icon: Icons.currency_bitcoin_rounded,
                  title: 'Crypto',
                  caption: 'Wallet address',
                  selected: method == GivingMethod.crypto,
                  onTap: () => onMethodChanged(GivingMethod.crypto),
                ),
              ),
            ],
          ),
          const SizedBox(height: 18),
          if (draft.hasStarted && draft.validationError != null)
            SettingsNotice(draft.validationError!, color: colors.roseDanger),
          switch (method) {
            GivingMethod.bank => _bankFields(context),
            GivingMethod.link => _linkFields(context),
            GivingMethod.crypto => _cryptoFields(context),
          },
        ],
      ),
    );

    final preview = SettingsGroup(
      title: 'Church giving slide',
      description: 'What the congregation sees.',
      child: _GivingPreview(
        method: method,
        bankRegion: bankRegion,
        bankNameController: bankNameController,
        accountNameController: accountNameController,
        accountNumberController: accountNumberController,
        routingNumberController: routingNumberController,
        ibanController: ibanController,
        swiftController: swiftController,
        urlController: urlController,
        cryptoAddressController: cryptoAddressController,
        cryptoAsset: cryptoAsset,
        cryptoNetwork: cryptoNetwork,
      ),
    );

    return SettingsColumns(left: methodGroup, right: preview);
  }

  Widget _bankFields(BuildContext context) {
    final colors = context.colors;
    final isNigeria = bankRegion == BankRegion.nigeria;
    final isUs = bankRegion == BankRegion.unitedStates;
    final isInternational = bankRegion == BankRegion.international;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SettingsField(
          label: 'Bank region',
          description: 'Use the format your church uses.',
          maxWidth: double.infinity,
          child: Row(
            children: [
              Expanded(
                child: _BankRegionTile(
                  label: 'Nigeria',
                  caption: 'NUBAN · NGN',
                  selected: bankRegion == BankRegion.nigeria,
                  onTap: () => onBankRegionChanged(BankRegion.nigeria),
                ),
              ),
              const SizedBox(width: 7),
              Expanded(
                child: _BankRegionTile(
                  label: 'United States',
                  caption: 'ACH · USD',
                  selected: bankRegion == BankRegion.unitedStates,
                  onTap: () => onBankRegionChanged(BankRegion.unitedStates),
                ),
              ),
              const SizedBox(width: 7),
              Expanded(
                child: _BankRegionTile(
                  label: 'International',
                  caption: 'IBAN · SWIFT',
                  selected: bankRegion == BankRegion.international,
                  onTap: () => onBankRegionChanged(BankRegion.international),
                ),
              ),
            ],
          ),
        ),
        SettingsField(
          label: 'Bank name',
          description: 'For example Access Bank or HSBC.',
          maxWidth: double.infinity,
          child: TextField(
            controller: bankNameController,
            style: OutfitStyle.get(fontSize: 14, color: colors.textPrimary),
            decoration: glassInputDecoration(
              context: context,
              hintText: isNigeria
                  ? 'Access Bank'
                  : isUs
                  ? 'Bank of America'
                  : 'HSBC',
              prefixIcon: Icon(
                Icons.account_balance_outlined,
                size: 17,
                color: colors.goldPrimary,
              ),
            ),
          ),
        ),
        SettingsField(
          label: 'Account name',
          description: 'Exactly as the bank shows it.',
          maxWidth: double.infinity,
          child: TextField(
            controller: accountNameController,
            style: OutfitStyle.get(fontSize: 14, color: colors.textPrimary),
            decoration: glassInputDecoration(
              context: context,
              hintText: 'Grace Chapel Outreach',
              prefixIcon: Icon(
                Icons.person_outline_rounded,
                size: 17,
                color: colors.goldPrimary,
              ),
            ),
          ),
        ),
        if (isNigeria)
          SettingsField(
            label: 'Account number',
            description: '10 digits. Spaces are ignored.',
            maxWidth: double.infinity,
            child: TextField(
              controller: accountNumberController,
              keyboardType: TextInputType.number,
              inputFormatters: [
                FilteringTextInputFormatter.digitsOnly,
                LengthLimitingTextInputFormatter(10),
              ],
              style: OutfitStyle.get(
                fontSize: 14,
                letterSpacing: 1.1,
                color: colors.textPrimary,
              ),
              decoration: glassInputDecoration(
                context: context,
                hintText: '0123456789',
                prefixIcon: Icon(
                  Icons.pin_outlined,
                  size: 17,
                  color: colors.goldPrimary,
                ),
              ),
            ),
          ),
        if (isUs) ...[
          SettingsField(
            label: 'ACH routing number',
            description: '9 digits, from the church statement.',
            maxWidth: double.infinity,
            child: TextField(
              controller: routingNumberController,
              keyboardType: TextInputType.number,
              inputFormatters: [
                FilteringTextInputFormatter.digitsOnly,
                LengthLimitingTextInputFormatter(9),
              ],
              style: OutfitStyle.get(
                fontSize: 14,
                letterSpacing: 1.1,
                color: colors.textPrimary,
              ),
              decoration: glassInputDecoration(
                context: context,
                hintText: '021000021',
                prefixIcon: Icon(
                  Icons.route_outlined,
                  size: 17,
                  color: colors.goldPrimary,
                ),
              ),
            ),
          ),
          SettingsField(
            label: 'Account number',
            description: '4 to 17 digits.',
            maxWidth: double.infinity,
            child: TextField(
              controller: accountNumberController,
              keyboardType: TextInputType.number,
              inputFormatters: [
                FilteringTextInputFormatter.digitsOnly,
                LengthLimitingTextInputFormatter(17),
              ],
              style: OutfitStyle.get(
                fontSize: 14,
                letterSpacing: 1.1,
                color: colors.textPrimary,
              ),
              decoration: glassInputDecoration(
                context: context,
                hintText: '000123456789',
                prefixIcon: Icon(
                  Icons.pin_outlined,
                  size: 17,
                  color: colors.goldPrimary,
                ),
              ),
            ),
          ),
        ],
        if (isInternational) ...[
          SettingsField(
            label: 'IBAN',
            description: 'From the church statement. Spaces are ignored.',
            maxWidth: double.infinity,
            child: TextField(
              controller: ibanController,
              textCapitalization: TextCapitalization.characters,
              style: OutfitStyle.get(
                fontSize: 13.5,
                letterSpacing: 0.8,
                color: colors.textPrimary,
              ),
              decoration: glassInputDecoration(
                context: context,
                hintText: 'GB29 NWBK 6016 1331 9268 19',
                prefixIcon: Icon(
                  Icons.public_rounded,
                  size: 17,
                  color: colors.goldPrimary,
                ),
              ),
            ),
          ),
          SettingsField(
            label: 'SWIFT / BIC',
            description: '8 or 11 characters. Also called BIC.',
            maxWidth: double.infinity,
            child: TextField(
              controller: swiftController,
              textCapitalization: TextCapitalization.characters,
              inputFormatters: [
                FilteringTextInputFormatter.allow(RegExp(r'[A-Za-z0-9]')),
                LengthLimitingTextInputFormatter(11),
              ],
              style: OutfitStyle.get(
                fontSize: 14,
                letterSpacing: 1.2,
                color: colors.textPrimary,
              ),
              decoration: glassInputDecoration(
                context: context,
                hintText: 'NWBKGB2L',
                prefixIcon: Icon(
                  Icons.swap_horiz_rounded,
                  size: 17,
                  color: colors.goldPrimary,
                ),
              ),
            ),
          ),
        ],
        SettingsHint(
          isNigeria
              ? 'Shown on the slide. Stored only on this computer.'
              : isUs
              ? 'The slide shows these as a USD transfer.'
              : 'The slide shows the IBAN and SWIFT / BIC.',
        ),
      ],
    );
  }

  Widget _linkFields(BuildContext context) {
    final colors = context.colors;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ValueListenableBuilder<TextEditingValue>(
          valueListenable: urlController,
          builder: (context, value, _) {
            final raw = value.text.trim();
            final valid = GivingDetails.canEncodeLink(raw);
            final incomplete = raw.isNotEmpty && !valid;
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                SettingsField(
                  label: 'Church giving link',
                  description:
                      'Flutterwave, Paystack, Stripe, Tithe.ly, or your '
                      'website.',
                  maxWidth: double.infinity,
                  child: TextField(
                    controller: urlController,
                    style: OutfitStyle.get(
                      fontSize: 14,
                      color: colors.textPrimary,
                    ),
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
                SizedBox(
                  height: 38,
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: GlassButton(
                      label: 'Open church page',
                      fontSize: 13,
                      icon: const Icon(Icons.open_in_new, size: 15),
                      onPressed: valid
                          ? () => _openGivingPage(context, raw)
                          : null,
                    ),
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
          'The QR code is drawn from this link. Stored only on this computer.',
        ),
      ],
    );
  }

  Widget _cryptoFields(BuildContext context) {
    final colors = context.colors;
    final networks = GivingDetails.cryptoNetworks[cryptoAsset] ?? const [];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: SettingsField(
                label: 'Coin',
                maxWidth: double.infinity,
                child: GlassSelect<String>(
                  value: cryptoAsset,
                  prefixIcon: Icon(
                    Icons.currency_bitcoin_rounded,
                    size: 15,
                    color: colors.goldPrimary,
                  ),
                  items: [
                    for (final asset in GivingDetails.cryptoAssets)
                      GlassSelectItem(value: asset, label: asset),
                  ],
                  onChanged: (value) {
                    if (value != null) onCryptoAssetChanged(value);
                  },
                ),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: SettingsField(
                label: 'Network',
                maxWidth: double.infinity,
                child: GlassSelect<String>(
                  value: networks.contains(cryptoNetwork)
                      ? cryptoNetwork
                      : (networks.isEmpty ? cryptoNetwork : networks.first),
                  prefixIcon: Icon(
                    Icons.hub_outlined,
                    size: 15,
                    color: colors.goldPrimary,
                  ),
                  items: [
                    for (final network in networks)
                      GlassSelectItem(value: network, label: network),
                  ],
                  onChanged: (value) {
                    if (value != null) onCryptoNetworkChanged(value);
                  },
                ),
              ),
            ),
          ],
        ),
        SettingsField(
          label: 'Wallet address',
          description:
              'The wallet that receives this coin. Copy it from the wallet '
              'itself.',
          maxWidth: double.infinity,
          child: TextField(
            controller: cryptoAddressController,
            maxLines: 2,
            minLines: 1,
            style: OutfitStyle.get(
              fontSize: 13.5,
              height: 1.35,
              letterSpacing: 0.3,
              color: colors.textPrimary,
            ),
            decoration: glassInputDecoration(
              context: context,
              hintText: 'Paste the wallet address',
              prefixIcon: Icon(
                Icons.account_balance_wallet_outlined,
                size: 17,
                color: colors.goldPrimary,
              ),
            ),
          ),
        ),
        SettingsNotice(
          'Send only $cryptoAsset on $cryptoNetwork. A wrong-network transfer '
          'cannot be recovered.',
          color: colors.goldPrimary,
        ),
        const SettingsHint(
          'The QR code is the main event. No one types the address.',
        ),
      ],
    );
  }
}

/// Small region choice inside the bank method: three equal tiles keep the
/// NUBAN / ACH / IBAN formats visible without a dropdown hiding two of them.
class _BankRegionTile extends StatelessWidget {
  final String label;
  final String caption;
  final bool selected;
  final VoidCallback onTap;

  const _BankRegionTile({
    required this.label,
    required this.caption,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(9),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 140),
          height: 54,
          padding: const EdgeInsets.fromLTRB(10, 8, 8, 7),
          decoration: BoxDecoration(
            color: selected
                ? colors.goldPrimary.withAlpha(context.isDark ? 24 : 14)
                : colors.surfaceVariant.withAlpha(context.isDark ? 38 : 70),
            borderRadius: BorderRadius.circular(9),
            border: Border.all(
              color: selected ? colors.goldPrimary : colors.borderSubtle,
              width: selected ? 1.3 : 1,
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: OutfitStyle.get(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w800,
                  color: selected ? colors.textPrimary : colors.textSecondary,
                ),
              ),
              const SizedBox(height: 1),
              Text(
                caption,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: OutfitStyle.get(
                  fontSize: 10.5,
                  letterSpacing: 0.2,
                  color: selected ? colors.goldPrimary : colors.textMuted,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _MethodTile extends StatelessWidget {
  final IconData icon;
  final String title;
  final String caption;
  final bool selected;
  final VoidCallback onTap;

  const _MethodTile({
    required this.icon,
    required this.title,
    required this.caption,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(10),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 140),
          padding: const EdgeInsets.fromLTRB(12, 12, 12, 11),
          decoration: BoxDecoration(
            color: selected
                ? colors.goldPrimary.withAlpha(context.isDark ? 26 : 16)
                : colors.surfaceVariant.withAlpha(context.isDark ? 46 : 90),
            borderRadius: BorderRadius.circular(10),
            border: Border.all(
              color: selected ? colors.goldPrimary : colors.borderSubtle,
              width: selected ? 1.4 : 1,
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(
                icon,
                size: 18,
                color: selected ? colors.goldPrimary : colors.textSecondary,
              ),
              const SizedBox(height: 9),
              Text(
                title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: OutfitStyle.get(
                  fontSize: 13,
                  fontWeight: FontWeight.w800,
                  color: selected ? colors.textPrimary : colors.textSecondary,
                ),
              ),
              const SizedBox(height: 1),
              Text(
                caption,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: OutfitStyle.get(fontSize: 11.5, color: colors.textMuted),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Compact, live version of the projected giving card. It listens to every
/// text controller directly so typing updates the bank number or QR without
/// rebuilding the whole settings pane.
class _GivingPreview extends StatelessWidget {
  final GivingMethod method;
  final BankRegion bankRegion;
  final TextEditingController bankNameController;
  final TextEditingController accountNameController;
  final TextEditingController accountNumberController;
  final TextEditingController routingNumberController;
  final TextEditingController ibanController;
  final TextEditingController swiftController;
  final TextEditingController urlController;
  final TextEditingController cryptoAddressController;
  final String cryptoAsset;
  final String cryptoNetwork;

  const _GivingPreview({
    required this.method,
    required this.bankRegion,
    required this.bankNameController,
    required this.accountNameController,
    required this.accountNumberController,
    required this.routingNumberController,
    required this.ibanController,
    required this.swiftController,
    required this.urlController,
    required this.cryptoAddressController,
    required this.cryptoAsset,
    required this.cryptoNetwork,
  });

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: Listenable.merge([
        bankNameController,
        accountNameController,
        accountNumberController,
        routingNumberController,
        ibanController,
        swiftController,
        urlController,
        cryptoAddressController,
      ]),
      builder: (context, _) {
        final draft = GivingDetails(
          method: method,
          bankRegion: bankRegion,
          bankName: bankNameController.text,
          accountName: accountNameController.text,
          accountNumber: accountNumberController.text,
          routingNumber: routingNumberController.text,
          iban: ibanController.text,
          swiftCode: swiftController.text,
          link: urlController.text,
          cryptoAsset: cryptoAsset,
          cryptoNetwork: cryptoNetwork,
          cryptoAddress: cryptoAddressController.text,
        );
        return Container(
          constraints: const BoxConstraints(minHeight: 300),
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
            child: draft.isReady
                ? switch (draft.method) {
                    GivingMethod.bank => _bankPreview(draft),
                    GivingMethod.link => _linkPreview(draft),
                    GivingMethod.crypto => _cryptoPreview(draft),
                  }
                : _emptyPreview(draft),
          ),
        );
      },
    );
  }

  Widget _bankPreview(GivingDetails draft) {
    final isNigeria = draft.bankRegion == BankRegion.nigeria;
    final isUs = draft.bankRegion == BankRegion.unitedStates;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          isNigeria
              ? 'GIVE BY TRANSFER'
              : isUs
              ? 'USD TRANSFER · ACH'
              : 'INTERNATIONAL TRANSFER',
          textAlign: TextAlign.center,
          style: OutfitStyle.get(
            fontSize: 10.5,
            fontWeight: FontWeight.w800,
            letterSpacing: 2.2,
            color: GivingPalette.goldLight,
          ),
        ),
        const SizedBox(height: 10),
        Text(
          draft.bankName,
          textAlign: TextAlign.center,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: OutfitStyle.get(
            fontSize: 17,
            fontWeight: FontWeight.w900,
            color: Colors.white,
          ),
        ),
        const SizedBox(height: 14),
        _previewLine('ACCOUNT NAME', draft.accountName),
        const SizedBox(height: 10),
        if (isNigeria)
          _previewLine(
            'ACCOUNT NUMBER',
            GivingDetails.formatAccountNumber(draft.accountNumber),
            letterSpacing: 1.6,
          ),
        if (isUs) ...[
          _previewLine(
            'ACH ROUTING',
            draft.cleanRoutingNumber,
            letterSpacing: 1.2,
          ),
          const SizedBox(height: 10),
          _previewLine(
            'ACCOUNT NUMBER',
            draft.cleanAccountNumber,
            letterSpacing: 0.8,
          ),
        ],
        if (!isNigeria && !isUs) ...[
          _previewLine(
            'IBAN',
            GivingDetails.formatIban(draft.cleanIban),
            fontSize: 12,
            letterSpacing: 0.7,
          ),
          const SizedBox(height: 10),
          _previewLine('SWIFT / BIC', draft.cleanSwiftCode, letterSpacing: 1.4),
        ],
      ],
    );
  }

  Widget _linkPreview(GivingDetails draft) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          'SCAN TO GIVE',
          style: OutfitStyle.get(
            fontSize: 11,
            fontWeight: FontWeight.w900,
            letterSpacing: 2.6,
            color: GivingPalette.goldLight,
          ),
        ),
        const SizedBox(height: 12),
        GivingQr(
          data: GivingQr.normalize(draft.link),
          size: 170,
          padding: 10,
          borderRadius: 10,
        ),
        const SizedBox(height: 12),
        Text(
          givingLinkLabel(draft.link),
          textAlign: TextAlign.center,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: OutfitStyle.get(
            fontSize: 14,
            fontWeight: FontWeight.w800,
            color: GivingPalette.goldLight,
          ),
        ),
        const SizedBox(height: 3),
        Text(
          'Open your phone camera and scan',
          textAlign: TextAlign.center,
          style: OutfitStyle.get(fontSize: 11.5, color: GivingPalette.slate),
        ),
      ],
    );
  }

  Widget _cryptoPreview(GivingDetails draft) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 5),
          decoration: BoxDecoration(
            color: GivingPalette.goldLight.withAlpha(20),
            borderRadius: BorderRadius.circular(30),
            border: Border.all(color: GivingPalette.goldLight.withAlpha(80)),
          ),
          child: Text(
            'SCAN TO SEND',
            style: OutfitStyle.get(
              fontSize: 10.5,
              fontWeight: FontWeight.w900,
              letterSpacing: 2,
              color: GivingPalette.goldLight,
            ),
          ),
        ),
        const SizedBox(height: 10),
        GivingQr(
          data: draft.cryptoAddress,
          size: 160,
          padding: 9,
          borderRadius: 10,
        ),
        const SizedBox(height: 11),
        Text(
          '${draft.cryptoAsset} on ${draft.cryptoNetwork}',
          textAlign: TextAlign.center,
          style: OutfitStyle.get(
            fontSize: 15,
            fontWeight: FontWeight.w900,
            color: Colors.white,
          ),
        ),
        const SizedBox(height: 3),
        Text(
          'Open your wallet and scan',
          textAlign: TextAlign.center,
          style: OutfitStyle.get(fontSize: 11.5, color: GivingPalette.slate),
        ),
      ],
    );
  }

  Widget _emptyPreview(GivingDetails draft) {
    final message =
        draft.validationError ??
        switch (draft.method) {
          GivingMethod.bank => 'Add bank details to preview them.',
          GivingMethod.link => 'Add a link to create the QR code.',
          GivingMethod.crypto => 'Add a wallet to show the QR code.',
        };
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 72,
          height: 72,
          decoration: BoxDecoration(
            color: GivingPalette.gold.withAlpha(26),
            shape: BoxShape.circle,
            border: Border.all(color: GivingPalette.gold.withAlpha(80)),
          ),
          child: Icon(
            switch (draft.method) {
              GivingMethod.bank => Icons.account_balance_outlined,
              GivingMethod.link => Icons.qr_code_2_rounded,
              GivingMethod.crypto => Icons.currency_bitcoin_rounded,
            },
            size: 36,
            color: GivingPalette.goldLight,
          ),
        ),
        const SizedBox(height: 14),
        Text(
          message,
          textAlign: TextAlign.center,
          style: OutfitStyle.get(
            fontSize: 13,
            height: 1.4,
            color: GivingPalette.slate,
          ),
        ),
      ],
    );
  }

  Widget _previewLine(
    String label,
    String value, {
    double letterSpacing = 0,
    double fontSize = 15,
  }) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          label,
          style: OutfitStyle.get(
            fontSize: 9,
            fontWeight: FontWeight.w700,
            letterSpacing: 1.8,
            color: GivingPalette.slate,
          ),
        ),
        const SizedBox(height: 3),
        Text(
          value,
          textAlign: TextAlign.center,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: OutfitStyle.get(
            fontSize: fontSize,
            fontWeight: FontWeight.w800,
            letterSpacing: letterSpacing,
            color: Colors.white,
          ),
        ),
      ],
    );
  }
}
