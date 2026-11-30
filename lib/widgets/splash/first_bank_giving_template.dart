import 'package:flutter/material.dart';

import '../../services/settings_service.dart';
import '../shared/text_style_cache.dart';

/// Standalone presentation widget for the First Bank Tithes & Offering display.
///
/// Designed specifically for projector/live stage presentation with maximized
/// screen presence, massive account number visibility, and prominent bank details.
class FirstBankGivingTemplate extends StatelessWidget {
  final double nameFontSize;
  final double taglineFontSize;

  const FirstBankGivingTemplate({
    super.key,
    required this.nameFontSize,
    required this.taglineFontSize,
  });

  @override
  Widget build(BuildContext context) {
    const goldPrimary = Color(0xFFF59E0B);
    const goldLight = Color(0xFFFDE68A);
    const navyDeep = Color(0xFF040E1C);
    const navyCard = Color(0xFF0C1B33);
    final settings = SettingsService.instance;
    final accountNumber = settings.givingAccountNumber.isEmpty
        ? '—'
        : settings.givingAccountNumber;
    final accountName = settings.givingAccountName.isEmpty
        ? '—'
        : settings.givingAccountName;
    final bankName = settings.givingBankName.isEmpty
        ? '—'
        : settings.givingBankName;

    // Responsive scaling based on nameFontSize, dramatically enlarged for full-screen impact
    final titleSize = (nameFontSize * 1.25).clamp(30.0, 76.0);
    final badgeTextSize = (taglineFontSize * 1.1).clamp(12.0, 22.0);
    final cardPaddingH = (nameFontSize * 1.6).clamp(44.0, 140.0);
    final cardPaddingV = (nameFontSize * 0.95).clamp(32.0, 80.0);
    final logoH = (nameFontSize * 1.5).clamp(48.0, 110.0);
    final accDigitSize = (nameFontSize * 2.35).clamp(52.0, 145.0);
    final labelSize = (nameFontSize * 0.58).clamp(14.0, 28.0);
    final detailValueSize = (nameFontSize * 0.95).clamp(22.0, 50.0);
    final quoteSize = (taglineFontSize * 0.9).clamp(11.0, 19.0);

    return FittedBox(
      fit: BoxFit.scaleDown,
      alignment: Alignment.center,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            // ── 1. Top Header: Title & Subtitle Badge ────────────────────────
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: (nameFontSize * 1.5).clamp(40.0, 90.0),
                  height: 3,
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      colors: [Colors.transparent, goldPrimary.withAlpha(220)],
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
                          color: goldPrimary.withAlpha(140),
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
                      colors: [goldPrimary.withAlpha(220), Colors.transparent],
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
                color: goldPrimary.withAlpha(35),
                borderRadius: BorderRadius.circular(30),
                border: Border.all(
                  color: goldPrimary.withAlpha(100),
                  width: 1.4,
                ),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    Icons.account_balance_wallet_outlined,
                    size: badgeTextSize * 1.25,
                    color: goldLight,
                  ),
                  const SizedBox(width: 8),
                  Text(
                    'ONLINE & DIRECT BANK TRANSFER',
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

            // ── 2. Master Glassmorphic Info Card (Dominant Stage Presence) ───
            Container(
              constraints: BoxConstraints(
                minWidth: (nameFontSize * 22.0).clamp(520.0, 1300.0),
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
                border: Border.all(
                  color: goldPrimary.withAlpha(180),
                  width: 2.2,
                ),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withAlpha(240),
                    blurRadius: 50,
                    offset: const Offset(0, 20),
                  ),
                  BoxShadow(
                    color: goldPrimary.withAlpha(55),
                    blurRadius: 60,
                    spreadRadius: 4,
                    offset: const Offset(0, 8),
                  ),
                ],
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  // Logo + Bank Badge Header inside card
                  Container(
                    padding: EdgeInsets.symmetric(
                      horizontal: nameFontSize * 0.55,
                      vertical: nameFontSize * 0.18,
                    ),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(nameFontSize * 0.22),
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black.withAlpha(160),
                          blurRadius: 20,
                          offset: const Offset(0, 6),
                        ),
                      ],
                    ),
                    child: Image.asset(
                      'assets/first_bank_logo.png',
                      height: logoH,
                      fit: BoxFit.contain,
                      errorBuilder: (_, _, _) => Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(
                            Icons.account_balance,
                            color: Color(0xFF002D62),
                            size: 32,
                          ),
                          const SizedBox(width: 12),
                          Text(
                            'FIRST BANK',
                            style: OutfitStyle.get(
                              fontWeight: FontWeight.w900,
                              fontSize: titleSize * 0.55,
                              color: const Color(0xFF002D62),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),

                  SizedBox(height: nameFontSize * 0.4),

                  // Divider with inner subtle glow
                  Container(
                    height: 2,
                    width: double.infinity,
                    constraints: BoxConstraints(maxWidth: nameFontSize * 18),
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        colors: [
                          Colors.transparent,
                          Colors.white.withAlpha(70),
                          goldPrimary.withAlpha(160),
                          Colors.white.withAlpha(70),
                          Colors.transparent,
                        ],
                      ),
                    ),
                  ),

                  SizedBox(height: nameFontSize * 0.35),

                  // Account Number Label
                  Text(
                    'ACCOUNT NUMBER',
                    style: OutfitStyle.get(
                      fontSize: labelSize,
                      fontWeight: FontWeight.w800,
                      letterSpacing: 4.5,
                      color: const Color(0xFF94A3B8),
                    ),
                  ),
                  const SizedBox(height: 6),
                  // Configured in Settings; nothing is hardcoded.
                  SelectableText(
                    accountNumber,
                    textAlign: TextAlign.center,
                    style: OutfitStyle.get(
                      fontSize: accDigitSize,
                      fontWeight: FontWeight.w900,
                      letterSpacing: (accDigitSize * 0.08).clamp(5.0, 12.0),
                      color: const Color(0xFFFFD159),
                      shadows: [
                        Shadow(
                          color: goldPrimary.withAlpha(220),
                          blurRadius: 36,
                          offset: const Offset(0, 2),
                        ),
                        Shadow(
                          color: Colors.black.withAlpha(220),
                          blurRadius: 16,
                          offset: const Offset(0, 4),
                        ),
                      ],
                    ),
                  ),

                  SizedBox(height: nameFontSize * 0.4),

                  // Dual detail cards: Bank Name & Account Name (High Prominence)
                  Wrap(
                    alignment: WrapAlignment.center,
                    spacing: nameFontSize * 0.45,
                    runSpacing: nameFontSize * 0.25,
                    children: [
                      _buildDetailCard(
                        label: 'BANK NAME',
                        value: bankName,
                        icon: Icons.account_balance_rounded,
                        valueColor: Colors.white,
                        labelSize: labelSize * 0.9,
                        valueSize: detailValueSize,
                        accentColor: const Color(0xFF38BDF8),
                      ),
                      _buildDetailCard(
                        label: 'ACCOUNT NAME',
                        value: accountName,
                        icon: Icons.verified_user_rounded,
                        valueColor: goldLight,
                        labelSize: labelSize * 0.9,
                        valueSize: detailValueSize,
                        accentColor: goldPrimary,
                      ),
                    ],
                  ),
                ],
              ),
            ),

            SizedBox(height: nameFontSize * 0.4),

            // ── 3. Scripture Benediction Footer ──────────────────────────────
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

  Widget _buildDetailCard({
    required String label,
    required String value,
    required IconData icon,
    required Color valueColor,
    required double labelSize,
    required double valueSize,
    required Color accentColor,
  }) {
    return Container(
      padding: EdgeInsets.symmetric(
        horizontal: valueSize * 0.85,
        vertical: valueSize * 0.48,
      ),
      decoration: BoxDecoration(
        color: const Color(0xFF071428).withAlpha(240),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: accentColor.withAlpha(85), width: 1.6),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withAlpha(160),
            blurRadius: 16,
            offset: const Offset(0, 5),
          ),
          BoxShadow(
            color: accentColor.withAlpha(25),
            blurRadius: 20,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            padding: EdgeInsets.all(valueSize * 0.34),
            decoration: BoxDecoration(
              color: accentColor.withAlpha(38),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Icon(icon, size: valueSize * 0.9, color: accentColor),
          ),
          SizedBox(width: valueSize * 0.5),
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                label,
                style: OutfitStyle.get(
                  fontSize: labelSize,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 2.2,
                  color: const Color(0xFF94A3B8),
                ),
              ),
              const SizedBox(height: 3),
              Text(
                value,
                style: OutfitStyle.get(
                  fontSize: valueSize,
                  fontWeight: FontWeight.w900,
                  letterSpacing: 0.5,
                  color: valueColor,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
