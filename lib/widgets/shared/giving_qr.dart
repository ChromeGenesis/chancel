import 'package:flutter/material.dart';
import 'package:qr_flutter/qr_flutter.dart';

/// Colours shared by the giving slide and its settings preview, so the small
/// preview actually looks like what the congregation will see.
abstract final class GivingPalette {
  static const Color gold = Color(0xFFF59E0B);
  static const Color goldLight = Color(0xFFFDE68A);
  static const Color navyDeep = Color(0xFF040E1C);
  static const Color navyCard = Color(0xFF0C1B33);
  static const Color slate = Color(0xFF94A3B8);
}

/// A high-contrast QR block rendered locally, not fetched from an image API.
///
/// Giving must work when the church network is down: the link is stored on the
/// machine and the code is drawn from it, so the projector never depends on a
/// remote QR service.
class GivingQr extends StatelessWidget {
  final String data;
  final double size;
  final double padding;
  final Color color;
  final Color background;
  final double borderRadius;

  const GivingQr({
    super.key,
    required this.data,
    required this.size,
    this.padding = 12,
    this.color = GivingPalette.navyDeep,
    this.background = Colors.white,
    this.borderRadius = 14,
  });

  /// Accepts the way people actually paste a link: `church.org/give` becomes
  /// `https://church.org/give`, while a full URL is left untouched.
  static String normalize(String value) {
    final trimmed = value.trim();
    if (trimmed.isEmpty) return '';
    final uri = Uri.tryParse(trimmed);
    if (uri != null && uri.hasScheme) return trimmed;
    return 'https://$trimmed';
  }

  /// A giving link is worth encoding only when it is a real web address. This
  /// also keeps invalid or half-typed text out of the QR painter.
  static bool canEncode(String value) {
    final normalized = normalize(value);
    if (normalized.isEmpty || normalized.length > 1200) return false;
    final uri = Uri.tryParse(normalized);
    return uri != null &&
        uri.host.isNotEmpty &&
        (uri.isScheme('http') || uri.isScheme('https'));
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: EdgeInsets.all(padding),
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(borderRadius),
      ),
      child: QrImageView(
        data: normalize(data),
        size: size,
        version: QrVersions.auto,
        gapless: true,
        backgroundColor: background,
        eyeStyle: QrEyeStyle(eyeShape: QrEyeShape.square, color: color),
        dataModuleStyle: QrDataModuleStyle(
          dataModuleShape: QrDataModuleShape.square,
          color: color,
        ),
      ),
    );
  }
}

/// The link without its scheme, which is what a person reads under the code.
String givingLinkLabel(String value) {
  final uri = Uri.tryParse(GivingQr.normalize(value));
  if (uri == null || uri.host.isEmpty) return value.trim();
  final host = uri.host.replaceFirst(RegExp(r'^www\.'), '');
  final path = uri.path == '/' ? '' : uri.path;
  final query = uri.hasQuery ? '?${uri.query}' : '';
  return '$host$path$query';
}
