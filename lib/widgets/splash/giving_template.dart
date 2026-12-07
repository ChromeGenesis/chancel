import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../models/giving_models.dart';
import '../shared/giving_qr.dart';
import '../shared/text_style_cache.dart';

/// Giving slide for tithes and offerings.
///
/// One method is shown at a time: the church's bank transfer details (NUBAN,
/// US ACH or international IBAN), a QR code for its giving page, or a crypto
/// wallet and network. All three are congregation-facing and belong to the
/// church — never a donation link for Chancel or its developer. The QR code is
/// drawn locally, so the slide works when the church network is down.
///
/// QR layouts deliberately give the code most of the screen. A wallet address
/// is not something anyone types from the back row; the code is the interface,
/// so it is sized from the stage rather than from the theme's text scale.
class GivingTemplate extends StatelessWidget {
  final double nameFontSize;
  final double taglineFontSize;

  /// Supplied by the display state: a projector engine reads these over IPC,
  /// since it cannot open SharedPreferences itself.
  final GivingDetails giving;

  const GivingTemplate({
    super.key,
    required this.nameFontSize,
    required this.taglineFontSize,
    this.giving = const GivingDetails(),
  });

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final stageHeight =
            constraints.maxHeight.isFinite && constraints.maxHeight > 0
            ? constraints.maxHeight
            : 720.0;
        final stageWidth =
            constraints.maxWidth.isFinite && constraints.maxWidth > 0
            ? constraints.maxWidth
            : 1280.0;

        // An unfinished choice falls back to the thank-you rather than showing
        // a half-filled bank or wallet card to the congregation.
        final ready = giving.isReady ? giving : null;
        final method = ready?.method;
        final isQr =
            method == GivingMethod.link || method == GivingMethod.crypto;

        final titleSize = (stageHeight * 0.078).clamp(16.0, 112.0);
        final badgeTextSize = (stageHeight * 0.026).clamp(8.0, 30.0);
        final quoteSize = (stageHeight * 0.021).clamp(7.0, 24.0);
        final labelSize = (stageHeight * 0.026).clamp(9.0, 30.0);
        final linkSize = (stageHeight * 0.055).clamp(12.0, 62.0);

        // The white block (code + quiet zone) is what the congregation sees.
        // The code itself gets 76% of it, which leaves roughly the four-module
        // quiet zone the QR standard expects.
        final qrBlock = math
            .min(stageHeight * 0.75, stageWidth * 0.47)
            .clamp(120.0, 820.0);

        final (badgeIcon, badgeLabel) = switch (method) {
          GivingMethod.bank => (
            Icons.account_balance_outlined,
            'GIVE BY TRANSFER',
          ),
          GivingMethod.link => (Icons.qr_code_2_rounded, 'SCAN TO GIVE'),
          GivingMethod.crypto => (
            Icons.currency_bitcoin_rounded,
            'GIVE CRYPTO',
          ),
          null => (Icons.volunteer_activism_outlined, 'GIVING'),
        };

        final content = Padding(
          padding: EdgeInsets.symmetric(
            horizontal: stageWidth * 0.02,
            vertical: stageHeight * 0.02,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              _header(titleSize),
              SizedBox(height: stageHeight * 0.025),
              if (isQr)
                _qrCard(
                  ready!,
                  qrBlock: qrBlock,
                  goldLight: GivingPalette.goldLight,
                )
              else ...[
                _modeBadge(
                  icon: badgeIcon,
                  label: badgeLabel,
                  textSize: badgeTextSize,
                ),
                SizedBox(height: stageHeight * 0.03),
                _card(
                  ready,
                  labelSize: labelSize,
                  linkSize: linkSize,
                  nameFontSize: nameFontSize,
                  qrBlock: qrBlock,
                  stageWidth: stageWidth,
                  goldLight: GivingPalette.goldLight,
                ),
                SizedBox(height: stageHeight * 0.025),
                _quote(quoteSize),
              ],
            ],
          ),
        );

        return FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.center,
          child: content,
        );
      },
    );
  }

  Widget _header(double titleSize) {
    const gold = GivingPalette.gold;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: (titleSize * 1.7).clamp(40.0, 120.0),
          height: 3,
          decoration: BoxDecoration(
            gradient: LinearGradient(
              colors: [Colors.transparent, gold.withAlpha(220)],
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20),
          child: Text(
            'TITHES & OFFERINGS',
            textAlign: TextAlign.center,
            style: OutfitStyle.get(
              fontSize: titleSize,
              fontWeight: FontWeight.w900,
              letterSpacing: titleSize * 0.1,
              color: Colors.white,
              shadows: [
                Shadow(
                  color: gold.withAlpha(140),
                  blurRadius: 36,
                  offset: const Offset(0, 2),
                ),
                Shadow(
                  color: Colors.black.withAlpha(240),
                  blurRadius: 20,
                  offset: const Offset(0, 4),
                ),
              ],
            ),
          ),
        ),
        Container(
          width: (titleSize * 1.7).clamp(40.0, 120.0),
          height: 3,
          decoration: BoxDecoration(
            gradient: LinearGradient(
              colors: [gold.withAlpha(220), Colors.transparent],
            ),
          ),
        ),
      ],
    );
  }

  Widget _modeBadge({
    required IconData icon,
    required String label,
    required double textSize,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 7),
      decoration: BoxDecoration(
        color: GivingPalette.gold.withAlpha(35),
        borderRadius: BorderRadius.circular(30),
        border: Border.all(
          color: GivingPalette.gold.withAlpha(100),
          width: 1.4,
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: textSize * 1.25, color: GivingPalette.goldLight),
          const SizedBox(width: 8),
          Text(
            label,
            style: OutfitStyle.get(
              fontSize: textSize,
              fontWeight: FontWeight.w700,
              letterSpacing: 2.6,
              color: GivingPalette.goldLight,
            ),
          ),
        ],
      ),
    );
  }

  Widget _card(
    GivingDetails? giving, {
    required double labelSize,
    required double linkSize,
    required double nameFontSize,
    required double qrBlock,
    required double stageWidth,
    required Color goldLight,
  }) {
    return Container(
      constraints: BoxConstraints(
        minWidth: (nameFontSize * 16.0).clamp(520.0, 960.0),
      ),
      padding: EdgeInsets.symmetric(
        horizontal: (nameFontSize * 1.7).clamp(44.0, 140.0),
        vertical: (nameFontSize * 1.0).clamp(32.0, 84.0),
      ),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: [
            GivingPalette.navyCard.withAlpha(245),
            GivingPalette.navyDeep,
          ],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(nameFontSize * 0.45),
        border: Border.all(
          color: GivingPalette.gold.withAlpha(180),
          width: 2.2,
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withAlpha(240),
            blurRadius: 50,
            offset: const Offset(0, 20),
          ),
          BoxShadow(
            color: GivingPalette.gold.withAlpha(55),
            blurRadius: 60,
            spreadRadius: 4,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: giving != null
          ? _bankCard(
              giving,
              labelSize: labelSize,
              linkSize: linkSize,
              goldLight: goldLight,
              stageWidth: stageWidth,
            )
          : _emptyCard(
              nameFontSize: nameFontSize,
              linkSize: linkSize,
              goldLight: goldLight,
            ),
    );
  }

  /// The main event for a link or wallet: a large high-contrast code with a
  /// short instruction beside it. No benediction here; every pixel goes to the
  /// thing people have to point a camera at.
  Widget _qrCard(
    GivingDetails giving, {
    required double qrBlock,
    required Color goldLight,
  }) {
    final isCrypto = giving.method == GivingMethod.crypto;
    // A giving page is stored without a scheme sometimes; the QR must carry a
    // full URL. A wallet address is already the exact payload and must never
    // be turned into one.
    final data = isCrypto
        ? giving.cryptoAddress
        : GivingQr.normalize(giving.link);
    final dataSize = qrBlock * 0.76;
    final quietZone = qrBlock * 0.12;
    final cardPadding = qrBlock * 0.055;
    final headline = qrBlock * 0.155;
    return Container(
      padding: EdgeInsets.symmetric(
        horizontal: cardPadding,
        vertical: cardPadding,
      ),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: [
            GivingPalette.navyCard.withAlpha(245),
            GivingPalette.navyDeep,
          ],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(qrBlock * 0.055),
        border: Border.all(
          color: GivingPalette.gold.withAlpha(200),
          width: 2.5,
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withAlpha(240),
            blurRadius: 56,
            offset: const Offset(0, 20),
          ),
          BoxShadow(
            color: GivingPalette.gold.withAlpha(70),
            blurRadius: 70,
            spreadRadius: 5,
          ),
        ],
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          GivingQr(
            data: data,
            size: dataSize,
            padding: quietZone,
            borderRadius: qrBlock * 0.022,
          ),
          SizedBox(width: qrBlock * 0.11),
          ConstrainedBox(
            constraints: BoxConstraints(maxWidth: qrBlock * 0.88),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  'SCAN',
                  style: OutfitStyle.get(
                    fontSize: headline,
                    fontWeight: FontWeight.w900,
                    letterSpacing: headline * 0.06,
                    height: 0.95,
                    color: goldLight,
                  ),
                ),
                Text(
                  isCrypto ? 'TO SEND' : 'TO GIVE',
                  style: OutfitStyle.get(
                    fontSize: headline,
                    fontWeight: FontWeight.w900,
                    letterSpacing: headline * 0.06,
                    height: 0.95,
                    color: Colors.white,
                  ),
                ),
                SizedBox(height: qrBlock * 0.055),
                if (isCrypto) ...[
                  Container(
                    padding: EdgeInsets.symmetric(
                      horizontal: qrBlock * 0.05,
                      vertical: qrBlock * 0.018,
                    ),
                    decoration: BoxDecoration(
                      color: goldLight.withAlpha(22),
                      borderRadius: BorderRadius.circular(30),
                      border: Border.all(color: goldLight.withAlpha(95)),
                    ),
                    child: Text(
                      '${giving.cryptoAsset} · ${giving.cryptoNetwork}',
                      style: OutfitStyle.get(
                        fontSize: qrBlock * 0.075,
                        fontWeight: FontWeight.w900,
                        letterSpacing: 1,
                        color: goldLight,
                      ),
                    ),
                  ),
                  SizedBox(height: qrBlock * 0.055),
                  Text(
                    'Open your wallet and scan',
                    style: OutfitStyle.get(
                      fontSize: qrBlock * 0.05,
                      fontWeight: FontWeight.w600,
                      height: 1.3,
                      color: GivingPalette.slate,
                    ),
                  ),
                  SizedBox(height: qrBlock * 0.04),
                  Text(
                    giving.cryptoAddress,
                    maxLines: 3,
                    overflow: TextOverflow.ellipsis,
                    style: OutfitStyle.get(
                      fontSize: qrBlock * 0.034,
                      fontWeight: FontWeight.w600,
                      height: 1.3,
                      letterSpacing: 0.2,
                      color: Colors.white.withAlpha(190),
                    ),
                  ),
                ] else ...[
                  Text(
                    givingLinkLabel(giving.link),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: OutfitStyle.get(
                      fontSize: qrBlock * 0.055,
                      fontWeight: FontWeight.w900,
                      height: 1.2,
                      color: goldLight,
                    ),
                  ),
                  SizedBox(height: qrBlock * 0.04),
                  Text(
                    'Open your phone camera and scan',
                    maxLines: 2,
                    style: OutfitStyle.get(
                      fontSize: qrBlock * 0.05,
                      fontWeight: FontWeight.w600,
                      height: 1.3,
                      color: GivingPalette.slate,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _bankCard(
    GivingDetails giving, {
    required double labelSize,
    required double linkSize,
    required Color goldLight,
    required double stageWidth,
  }) {
    final isNigeria = giving.bankRegion == BankRegion.nigeria;
    final isUs = giving.bankRegion == BankRegion.unitedStates;
    final lines = <(String, String)>[
      ('ACCOUNT NAME', giving.accountName),
      if (isNigeria)
        (
          'ACCOUNT NUMBER',
          GivingDetails.formatAccountNumber(giving.accountNumber),
        ),
      if (isUs) ...[
        ('ACH ROUTING', giving.cleanRoutingNumber),
        ('ACCOUNT NUMBER', giving.cleanAccountNumber),
      ],
      if (!isNigeria && !isUs) ...[
        ('IBAN', GivingDetails.formatIban(giving.cleanIban)),
        ('SWIFT / BIC', giving.cleanSwiftCode),
      ],
    ];
    final overline = isNigeria
        ? 'BANK TRANSFER · NGN'
        : isUs
        ? 'USD TRANSFER · ACH'
        : 'INTERNATIONAL TRANSFER';
    final footer = isNigeria
        ? 'Use your bank app or USSD to transfer'
        : isUs
        ? 'Send a USD transfer by ACH or wire'
        : 'Send an international transfer with these details';

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        Text(
          overline,
          textAlign: TextAlign.center,
          style: OutfitStyle.get(
            fontSize: labelSize * 0.82,
            fontWeight: FontWeight.w800,
            letterSpacing: 3.2,
            color: goldLight,
          ),
        ),
        SizedBox(height: labelSize * 0.7),
        Text(
          giving.bankName,
          textAlign: TextAlign.center,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: OutfitStyle.get(
            fontSize: linkSize * 1.05,
            fontWeight: FontWeight.w900,
            color: Colors.white,
          ),
        ),
        SizedBox(height: labelSize * 0.8),
        Container(
          width: math.min(
            (linkSize * 18).clamp(420.0, 760.0),
            stageWidth * 0.72,
          ),
          padding: EdgeInsets.symmetric(
            horizontal: labelSize * 1.1,
            vertical: labelSize * 0.9,
          ),
          decoration: BoxDecoration(
            color: Colors.white.withAlpha(12),
            borderRadius: BorderRadius.circular(labelSize * 0.7),
            border: Border.all(color: goldLight.withAlpha(55)),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              for (var i = 0; i < lines.length; i++) ...[
                if (i > 0) SizedBox(height: labelSize * 0.75),
                _bankLine(
                  lines[i].$1,
                  lines[i].$2,
                  labelSize,
                  valueLetterSpacing: i == 0 ? 0 : 1.4,
                  compact:
                      (lines[i].$1 == 'IBAN' || lines[i].$1 == 'SWIFT / BIC'),
                  maxWidth: stageWidth * 0.66,
                ),
              ],
            ],
          ),
        ),
        SizedBox(height: labelSize * 0.7),
        Text(
          footer,
          textAlign: TextAlign.center,
          style: OutfitStyle.get(
            fontSize: labelSize * 0.8,
            fontWeight: FontWeight.w600,
            color: GivingPalette.slate,
          ),
        ),
      ],
    );
  }

  Widget _bankLine(
    String label,
    String value,
    double labelSize, {
    double valueLetterSpacing = 0,
    bool compact = false,
    double? maxWidth,
  }) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          label,
          style: OutfitStyle.get(
            fontSize: labelSize * 0.7,
            fontWeight: FontWeight.w700,
            letterSpacing: 2.4,
            color: GivingPalette.slate,
          ),
        ),
        const SizedBox(height: 5),
        ConstrainedBox(
          constraints: BoxConstraints(
            maxWidth: maxWidth ?? (labelSize * 20).clamp(380.0, 760.0),
          ),
          child: Text(
            value,
            textAlign: TextAlign.center,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: OutfitStyle.get(
              fontSize: labelSize * (compact ? 0.95 : 1.15),
              fontWeight: FontWeight.w800,
              letterSpacing: valueLetterSpacing,
              color: Colors.white,
            ),
          ),
        ),
      ],
    );
  }

  Widget _emptyCard({
    required double nameFontSize,
    required double linkSize,
    required Color goldLight,
  }) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          padding: EdgeInsets.all(nameFontSize * 0.42),
          decoration: BoxDecoration(
            color: GivingPalette.gold.withAlpha(28),
            shape: BoxShape.circle,
            border: Border.all(color: GivingPalette.gold.withAlpha(90)),
          ),
          child: Icon(
            Icons.volunteer_activism_rounded,
            size: nameFontSize * 1.7,
            color: goldLight,
          ),
        ),
        SizedBox(height: nameFontSize * 0.45),
        Text(
          'Thank you for your generosity',
          textAlign: TextAlign.center,
          style: OutfitStyle.get(
            fontSize: linkSize,
            fontWeight: FontWeight.w800,
            color: Colors.white,
          ),
        ),
      ],
    );
  }

  Widget _quote(double quoteSize) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 26, vertical: 11),
      decoration: BoxDecoration(
        color: Colors.black.withAlpha(130),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: Colors.white.withAlpha(18), width: 1),
      ),
      child: RichText(
        textAlign: TextAlign.center,
        text: TextSpan(
          style: OutfitStyle.get(
            fontSize: quoteSize,
            fontStyle: FontStyle.italic,
            color: Colors.white.withAlpha(220),
            height: 1.45,
            shadows: [
              Shadow(
                color: Colors.black.withAlpha(220),
                blurRadius: 8,
                offset: const Offset(0, 1),
              ),
            ],
          ),
          children: [
            const TextSpan(
              text:
                  '"Every man according as he purposeth in his heart, so let '
                  'him give; not grudgingly, or of necessity: for God loveth '
                  'a cheerful giver."\n',
            ),
            TextSpan(
              text: '— 2 Corinthians 9:7',
              style: OutfitStyle.get(
                fontSize: quoteSize,
                fontWeight: FontWeight.w700,
                fontStyle: FontStyle.normal,
                color: GivingPalette.goldLight,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
