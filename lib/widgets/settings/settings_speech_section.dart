import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../services/theme_service.dart';
import '../glass_widgets.dart';

class SettingsSpeechSection extends StatelessWidget {
  final TextEditingController keyController;

  const SettingsSpeechSection({super.key, required this.keyController});

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Deepgram Live Speech API Key',
          style: GoogleFonts.outfit(
            fontSize: 11,
            fontWeight: FontWeight.w600,
            color: colors.textSecondary,
          ),
        ),
        const SizedBox(height: 4),
        TextField(
          controller: keyController,
          obscureText: true,
          style: GoogleFonts.outfit(fontSize: 12, color: colors.textPrimary),
          decoration: glassInputDecoration(
            context: context,
            hintText: 'Paste Deepgram API Key (nova-3 model)',
            prefixIcon: Icon(Icons.key, size: 16, color: colors.goldPrimary),
          ),
        ),
        const SizedBox(height: 6),
        Text(
          'Processes preacher audio in real-time in ~200ms with near-zero latency.',
          style: GoogleFonts.outfit(
            fontSize: 10.5,
            color: colors.textSecondary,
          ),
        ),
      ],
    );
  }
}
