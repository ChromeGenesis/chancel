import 'package:flutter/material.dart';
import '../shared/text_style_cache.dart';

import '../../services/theme_service.dart';

/// Frosted input decoration helper for text fields.
InputDecoration glassInputDecoration({
  required BuildContext context,
  required String hintText,
  Widget? prefixIcon,
  Widget? suffixIcon,
}) {
  final colors = context.colors;

  return InputDecoration(
    hintText: hintText,
    hintStyle: OutfitStyle.get(color: colors.textMuted, fontSize: 12),
    prefixIcon: prefixIcon,
    suffixIcon: suffixIcon,
    filled: true,
    fillColor: colors.inputBackground,
    contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
    border: OutlineInputBorder(
      borderRadius: BorderRadius.circular(10),
      borderSide: BorderSide(color: colors.inputBorder, width: 1.0),
    ),
    enabledBorder: OutlineInputBorder(
      borderRadius: BorderRadius.circular(10),
      borderSide: BorderSide(color: colors.inputBorder, width: 1.0),
    ),
    focusedBorder: OutlineInputBorder(
      borderRadius: BorderRadius.circular(10),
      borderSide: BorderSide(color: colors.goldPrimary, width: 1.5),
    ),
  );
}
