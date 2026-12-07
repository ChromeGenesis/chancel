import 'package:flutter/material.dart';

import '../shared/giving_qr.dart';
import '../shared/text_style_cache.dart';

/// Giving slide for tithes and offerings.
///
/// The congregation gets a QR code for the church's own tithes and offerings
/// page — not the operator's bank account details, and not a donation link for
/// Chancel's developer. Chancel stores one church link and draws the code
/// locally; no payment provider account is connected to the app.
class GivingTemplate extends StatelessWidget {
  final double nameFontSize;
  final double taglineFontSize;

  /// Supplied by the display state: a projector engine reads the link over
  /// IPC, since it cannot open SharedPreferences itself.
  final String givingUrl;

  const GivingTemplate({
    super.key,
    required this.nameFontSize,
    required this.taglineFontSize,
    this.givingUrl = '',
  });

  @override
  Widget build(BuildContext context) {
    final link = givingUrl.trim();
    final hasLink = GivingQr.canEncode(link);

    // Responsive scaling based on nameFontSize, enlarged for full-screen
    // impact.
    final titleSize = (nameFontSize * 1.25).clamp(30.0, 76.0);
    final badgeTextSize = (taglineFontSize * 1.1).clamp(12.0, 22.0);
    final cardPaddingH = (nameFontSize * 1.7).clamp(44.0, 140.0);
    final cardPaddingV = (nameFontSize * 1.0).clamp(32.0, 84.0);
    final qrSize = (nameFontSize * 6.2).clamp(230.0, 400.0);
    final labelSize = (nameFontSize * 0.58).clamp(14.0, 28.0);
    final linkSize = (nameFontSize * 0.9).clamp(22.0, 46.0);
    final quoteSize = (taglineFontSize * 0.9).clamp(11.0, 19.0);
    const gold = GivingPalette.gold;
    const goldLight = GivingPalette.goldLight;
    const navyDeep = GivingPalette.navyDeep;
    const navyCard = GivingPalette.navyCard;

    return FittedBox(
      fit: BoxFit.scaleDown,
      alignment: Alignment.center,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            // ── 1. Top Header: Title & Subtitle Badge ──────────────────────
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: (nameFontSize * 1.5).clamp(40.0, 90.0),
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
                  width: (nameFontSize * 1.5).clamp(40.0, 90.0),
                  height: 3,
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      colors: [gold.withAlpha(220), Colors.transparent],
                    ),
                  ),
                ),
              ],
            ),

            SizedBox(height: nameFontSize * 0.15),

            // Mode Pill Badge
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 7),
              decoration: BoxDecoration(
                color: gold.withAlpha(35),
                borderRadius: BorderRadius.circular(30),
                border: Border.all(color: gold.withAlpha(100), width: 1.4),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    hasLink
                        ? Icons.qr_code_2_rounded
                        : Icons.volunteer_activism_outlined,
                    size: badgeTextSize * 1.25,
                    color: goldLight,
                  ),
                  const SizedBox(width: 8),
                  Text(
                    hasLink ? 'SCAN TO GIVE' : 'GIVING',
                    style: OutfitStyle.get(
                      fontSize: badgeTextSize,
                      fontWeight: FontWeight.w700,
                      letterSpacing: 2.6,
                      color: goldLight,
                    ),
                  ),
                ],
              ),
            ),

            SizedBox(height: nameFontSize * 0.45),

            // ── 2. QR card ─────────────────────────────────────────────────
            Container(
              constraints: BoxConstraints(
                minWidth: (nameFontSize * 16.0).clamp(520.0, 960.0),
              ),
              padding: EdgeInsets.symmetric(
                horizontal: cardPaddingH,
                vertical: cardPaddingV,
              ),
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  colors: [navyCard.withAlpha(245), navyDeep.withAlpha(255)],
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                ),
                borderRadius: BorderRadius.circular(nameFontSize * 0.45),
                border: Border.all(color: gold.withAlpha(180), width: 2.2),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withAlpha(240),
                    blurRadius: 50,
                    offset: const Offset(0, 20),
                  ),
                  BoxShadow(
                    color: gold.withAlpha(55),
                    blurRadius: 60,
                    spreadRadius: 4,
                    offset: const Offset(0, 8),
                  ),
                ],
              ),
              child: hasLink
                  ? Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        GivingQr(
                          data: link,
                          size: qrSize,
                          padding: qrSize * 0.045,
                          borderRadius: nameFontSize * 0.3,
                        ),
                        SizedBox(height: nameFontSize * 0.38),
                        Text(
                          givingLinkLabel(link),
                          textAlign: TextAlign.center,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: OutfitStyle.get(
                            fontSize: linkSize,
                            fontWeight: FontWeight.w800,
                            color: goldLight,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          'Scan the code with your phone camera',
                          textAlign: TextAlign.center,
                          style: OutfitStyle.get(
                            fontSize: labelSize * 0.82,
                            fontWeight: FontWeight.w600,
                            color: GivingPalette.slate,
                          ),
                        ),
                      ],
                    )
                  : Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Container(
                          padding: EdgeInsets.all(nameFontSize * 0.42),
                          decoration: BoxDecoration(
                            color: gold.withAlpha(28),
                            shape: BoxShape.circle,
                            border: Border.all(color: gold.withAlpha(90)),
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
                    ),
            ),

            SizedBox(height: nameFontSize * 0.4),

            // ── 3. Scripture Benediction Footer ────────────────────────────
            Container(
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
                          '"Every man according as he purposeth in his heart, so let him give; not grudgingly, or of necessity: for God loveth a cheerful giver."\n',
                    ),
                    TextSpan(
                      text: '— 2 Corinthians 9:7',
                      style: OutfitStyle.get(
                        fontSize: quoteSize,
                        fontWeight: FontWeight.w700,
                        fontStyle: FontStyle.normal,
                        color: goldLight,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
