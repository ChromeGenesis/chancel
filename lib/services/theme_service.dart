import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:shared_preferences/shared_preferences.dart';

class RhemaColors extends ThemeExtension<RhemaColors> {
  final Color scaffoldBackground;
  final Color surface;
  final Color surfaceGlass;
  final Color surfaceVariant;
  final Color borderGlass;
  final Color borderSubtle;
  final Color goldPrimary;
  final Color goldGlow;
  final Color emeraldLive;
  final Color roseDanger;
  final Color textPrimary;
  final Color textSecondary;
  final Color textMuted;
  final Color textGold;
  final Color divider;
  final Color inputBackground;
  final Color inputBorder;
  final Color liveBadgeBackground;
  final Color liveBadgeText;
  final bool isDark;

  const RhemaColors({
    required this.scaffoldBackground,
    required this.surface,
    required this.surfaceGlass,
    required this.surfaceVariant,
    required this.borderGlass,
    required this.borderSubtle,
    required this.goldPrimary,
    required this.goldGlow,
    required this.emeraldLive,
    required this.roseDanger,
    required this.textPrimary,
    required this.textSecondary,
    required this.textMuted,
    required this.textGold,
    required this.divider,
    required this.inputBackground,
    required this.inputBorder,
    required this.liveBadgeBackground,
    required this.liveBadgeText,
    required this.isDark,
  });

  @override
  ThemeExtension<RhemaColors> copyWith({
    Color? scaffoldBackground,
    Color? surface,
    Color? surfaceGlass,
    Color? surfaceVariant,
    Color? borderGlass,
    Color? borderSubtle,
    Color? goldPrimary,
    Color? goldGlow,
    Color? emeraldLive,
    Color? roseDanger,
    Color? textPrimary,
    Color? textSecondary,
    Color? textMuted,
    Color? textGold,
    Color? divider,
    Color? inputBackground,
    Color? inputBorder,
    Color? liveBadgeBackground,
    Color? liveBadgeText,
    bool? isDark,
  }) {
    return RhemaColors(
      scaffoldBackground: scaffoldBackground ?? this.scaffoldBackground,
      surface: surface ?? this.surface,
      surfaceGlass: surfaceGlass ?? this.surfaceGlass,
      surfaceVariant: surfaceVariant ?? this.surfaceVariant,
      borderGlass: borderGlass ?? this.borderGlass,
      borderSubtle: borderSubtle ?? this.borderSubtle,
      goldPrimary: goldPrimary ?? this.goldPrimary,
      goldGlow: goldGlow ?? this.goldGlow,
      emeraldLive: emeraldLive ?? this.emeraldLive,
      roseDanger: roseDanger ?? this.roseDanger,
      textPrimary: textPrimary ?? this.textPrimary,
      textSecondary: textSecondary ?? this.textSecondary,
      textMuted: textMuted ?? this.textMuted,
      textGold: textGold ?? this.textGold,
      divider: divider ?? this.divider,
      inputBackground: inputBackground ?? this.inputBackground,
      inputBorder: inputBorder ?? this.inputBorder,
      liveBadgeBackground: liveBadgeBackground ?? this.liveBadgeBackground,
      liveBadgeText: liveBadgeText ?? this.liveBadgeText,
      isDark: isDark ?? this.isDark,
    );
  }

  @override
  ThemeExtension<RhemaColors> lerp(
    ThemeExtension<RhemaColors>? other,
    double t,
  ) {
    if (other is! RhemaColors) return this;
    return RhemaColors(
      scaffoldBackground: Color.lerp(
        scaffoldBackground,
        other.scaffoldBackground,
        t,
      )!,
      surface: Color.lerp(surface, other.surface, t)!,
      surfaceGlass: Color.lerp(surfaceGlass, other.surfaceGlass, t)!,
      surfaceVariant: Color.lerp(surfaceVariant, other.surfaceVariant, t)!,
      borderGlass: Color.lerp(borderGlass, other.borderGlass, t)!,
      borderSubtle: Color.lerp(borderSubtle, other.borderSubtle, t)!,
      goldPrimary: Color.lerp(goldPrimary, other.goldPrimary, t)!,
      goldGlow: Color.lerp(goldGlow, other.goldGlow, t)!,
      emeraldLive: Color.lerp(emeraldLive, other.emeraldLive, t)!,
      roseDanger: Color.lerp(roseDanger, other.roseDanger, t)!,
      textPrimary: Color.lerp(textPrimary, other.textPrimary, t)!,
      textSecondary: Color.lerp(textSecondary, other.textSecondary, t)!,
      textMuted: Color.lerp(textMuted, other.textMuted, t)!,
      textGold: Color.lerp(textGold, other.textGold, t)!,
      divider: Color.lerp(divider, other.divider, t)!,
      inputBackground: Color.lerp(inputBackground, other.inputBackground, t)!,
      inputBorder: Color.lerp(inputBorder, other.inputBorder, t)!,
      liveBadgeBackground: Color.lerp(
        liveBadgeBackground,
        other.liveBadgeBackground,
        t,
      )!,
      liveBadgeText: Color.lerp(liveBadgeText, other.liveBadgeText, t)!,
      isDark: t < 0.5 ? isDark : other.isDark,
    );
  }
}

class AppThemeService extends ChangeNotifier {
  static final AppThemeService instance = AppThemeService._();

  static const String _storageKey = 'rhema_theme_mode';
  ThemeMode _themeMode = ThemeMode.dark;

  ThemeMode get themeMode => _themeMode;
  bool get isDark => _themeMode == ThemeMode.dark;

  AppThemeService._() {
    _loadTheme();
  }

  Future<void> _loadTheme() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final saved = prefs.getString(_storageKey);
      if (saved != null) {
        if (saved == 'light') {
          _themeMode = ThemeMode.light;
        } else if (saved == 'system') {
          _themeMode = ThemeMode.system;
        } else {
          _themeMode = ThemeMode.dark;
        }
        notifyListeners();
      }
    } catch (e) {
      debugPrint('Error loading theme mode: $e');
    }
  }

  Future<void> setThemeMode(ThemeMode mode) async {
    _themeMode = mode;
    notifyListeners();
    try {
      final prefs = await SharedPreferences.getInstance();
      final modeStr = mode == ThemeMode.light
          ? 'light'
          : mode == ThemeMode.system
          ? 'system'
          : 'dark';
      await prefs.setString(_storageKey, modeStr);
    } catch (e) {
      debugPrint('Error saving theme mode: $e');
    }
  }

  static const darkColors = RhemaColors(
    scaffoldBackground: Color(0xFF000000), // Pure black
    surface: Color(0xFF0A0A0A), // Near-black
    surfaceGlass: Color(0xFF0A0A0A),
    surfaceVariant: Color(0xFF161616), // Lifted near-black
    borderGlass: Color(0x28FFFFFF), // 16% white
    borderSubtle: Color(0x1AFFFFFF), // 10% white
    goldPrimary: Color(0xFFF59E0B), // Amber-500
    goldGlow: Color(0x50F59E0B),
    emeraldLive: Color(0xFF10B981), // Emerald-500
    roseDanger: Color(0xFFEF4444), // Red-500
    textPrimary: Color(0xFFF8FAFC), // Slate-50
    textSecondary: Color(0xFF94A3B8), // Slate-400
    textMuted: Color(0xFF64748B), // Slate-500
    textGold: Color(0xFFFBBF24), // Amber-400
    divider: Color(0x1AFFFFFF),
    inputBackground: Color(0xCC000000),
    inputBorder: Color(0x28FFFFFF),
    liveBadgeBackground: Color(0xFF10B981),
    liveBadgeText: Color(0xFF000000),
    isDark: true,
  );

  static const lightColors = RhemaColors(
    scaffoldBackground: Color(0xFFF1F5F9), // Slate-100
    surface: Color(0xFFFFFFFF), // Pure white
    surfaceGlass: Color(0xF0FFFFFF),
    surfaceVariant: Color(0xFFE2E8F0), // Slate-200
    borderGlass: Color(0x1F000000), // 12% black
    borderSubtle: Color(0x14000000), // 8% black
    goldPrimary: Color(0xFFD97706), // Amber-600
    goldGlow: Color(0x40D97706),
    emeraldLive: Color(0xFF059669), // Emerald-600
    roseDanger: Color(0xFFDC2626), // Red-600
    textPrimary: Color(0xFF0F172A), // Slate-900
    textSecondary: Color(0xFF475569), // Slate-600
    textMuted: Color(0xFF94A3B8), // Slate-400
    textGold: Color(0xFFD97706), // Amber-600
    divider: Color(0x14000000),
    inputBackground: Color(0xF5FFFFFF),
    inputBorder: Color(0x1F000000),
    liveBadgeBackground: Color(0xFF059669),
    liveBadgeText: Color(0xFFFFFFFF),
    isDark: false,
  );

  static ThemeData get darkTheme {
    return ThemeData(
      brightness: Brightness.dark,
      scaffoldBackgroundColor: darkColors.scaffoldBackground,
      canvasColor: darkColors.surface,
      cardColor: darkColors.surface,
      splashFactory: InkSparkle.splashFactory,
      colorScheme: ColorScheme.dark(
        primary: darkColors.goldPrimary,
        secondary: darkColors.emeraldLive,
        surface: darkColors.surface,
        surfaceContainerHighest: darkColors.surfaceVariant,
        error: darkColors.roseDanger,
        onPrimary: darkColors.scaffoldBackground,
        onSurface: darkColors.textPrimary,
      ),
      textTheme: GoogleFonts.outfitTextTheme(ThemeData.dark().textTheme),
      dividerTheme: DividerThemeData(color: darkColors.divider, thickness: 1),
      cardTheme: const CardThemeData(clipBehavior: Clip.antiAlias),
      popupMenuTheme: PopupMenuThemeData(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        surfaceTintColor: Colors.transparent,
      ),
      dialogTheme: DialogThemeData(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        clipBehavior: Clip.antiAlias,
      ),
      extensions: const [darkColors],
      useMaterial3: true,
    );
  }

  static ThemeData get lightTheme {
    return ThemeData(
      brightness: Brightness.light,
      scaffoldBackgroundColor: lightColors.scaffoldBackground,
      canvasColor: lightColors.surface,
      cardColor: lightColors.surface,
      splashFactory: InkSparkle.splashFactory,
      colorScheme: ColorScheme.light(
        primary: lightColors.goldPrimary,
        secondary: lightColors.emeraldLive,
        surface: lightColors.surface,
        surfaceContainerHighest: lightColors.surfaceVariant,
        error: lightColors.roseDanger,
        onPrimary: Colors.white,
        onSurface: lightColors.textPrimary,
      ),
      textTheme: GoogleFonts.outfitTextTheme(ThemeData.light().textTheme),
      dividerTheme: DividerThemeData(color: lightColors.divider, thickness: 1),
      cardTheme: const CardThemeData(clipBehavior: Clip.antiAlias),
      popupMenuTheme: PopupMenuThemeData(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        surfaceTintColor: Colors.transparent,
      ),
      dialogTheme: DialogThemeData(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        clipBehavior: Clip.antiAlias,
      ),
      extensions: const [lightColors],
      useMaterial3: true,
    );
  }

  static const RhemaColors fallbackDark = darkColors;
  static const RhemaColors fallbackLight = lightColors;
}

extension RhemaColorsExt on RhemaColors {
  Color get primary => goldPrimary;
  Color get foreground => textPrimary;
  Color get background => scaffoldBackground;
  Color get border => isDark ? Colors.white : Colors.black;
}

extension RhemaThemeExtension on BuildContext {
  RhemaColors get colors =>
      Theme.of(this).extension<RhemaColors>() ??
      (Theme.of(this).brightness == Brightness.dark
          ? AppThemeService.darkColors
          : AppThemeService.lightColors);
  RhemaColors get cs => colors;
  ThemeData get theme => Theme.of(this);
  bool get isDark => Theme.of(this).brightness == Brightness.dark;
  bool get isLight => Theme.of(this).brightness == Brightness.light;
}
