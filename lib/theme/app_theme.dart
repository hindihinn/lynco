import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/intl.dart';

/// Palet warna resmi butik Ly & Co.
/// Terinspirasi langsung dari fasad travertine, panel fluted light oak,
/// aksen champagne brass backlit, detail dusty rose, dan frame deep espresso.
class LyColors {
  static const Color alabaster = Color(0xFFFAF6F0);
  static const Color warmCanvas = Color(0xFFF3ECE1);
  static const Color lightOak = Color(0xFFEBE0D0);
  static const Color oakBorder = Color(0xFFE1D2BD);
  static const Color espresso = Color(0xFF3A2A20);
  static const Color espressoDark = Color(0xFF261A13);
  static const Color espressoMuted = Color(0xFF725E51);
  static const Color champagneBrass = Color(0xFFC4A062);
  static const Color brassGlow = Color(0xFFEED6A1);
  static const Color brassLight = Color(0xFFE8D7B8);
  static const Color dustyRose = Color(0xFFC58E8A);
  static const Color dustyRoseSoft = Color(0xFFF7EBEB);
  static const Color pureWhite = Color(0xFFFFFFFF);

  static const Color statusGreen = Color(0xFF2E7D52);
  static const Color statusGreenBg = Color(0xFFEAF6EF);
  static const Color statusAmber = Color(0xFFB57A1A);
  static const Color statusAmberBg = Color(0xFFFDF4E3);
  static const Color statusRed = Color(0xFFB63E3E);
  static const Color statusRedBg = Color(0xFFFCEBEB);
}

class LyFormat {
  static final NumberFormat _idr = NumberFormat.currency(
    locale: 'id_ID',
    symbol: 'Rp ',
    decimalDigits: 0,
  );

  static String rupiah(num value) => _idr.format(value);

  static Color hexToColor(String hex) {
    final cleaned = hex.replaceAll('#', '').trim();
    if (cleaned.length == 6) {
      final parsed = int.tryParse('FF$cleaned', radix: 16);
      if (parsed != null) return Color(parsed);
    }
    if (cleaned.length == 8) {
      final parsed = int.tryParse(cleaned, radix: 16);
      if (parsed != null) return Color(parsed);
    }
    return LyColors.espresso;
  }

  static String initials(String name) {
    final parts = name.trim().split(RegExp(r'\s+')).where((p) => p.isNotEmpty).toList();
    if (parts.isEmpty) return 'LC';
    if (parts.length == 1) {
      return parts.first.substring(0, parts.first.length >= 2 ? 2 : 1).toUpperCase();
    }
    return '${parts.first[0]}${parts.last[0]}'.toUpperCase();
  }

  static const List<String> _idMonths = [
    'Januari',
    'Februari',
    'Maret',
    'April',
    'Mei',
    'Juni',
    'Juli',
    'Agustus',
    'September',
    'Oktober',
    'November',
    'Desember',
  ];

  static String indonesianMonthYear(DateTime date) {
    return '${_idMonths[date.month - 1]} ${date.year}';
  }
}

class LyTheme {
  static ThemeData build() {
    final baseText = GoogleFonts.plusJakartaSansTextTheme();
    return ThemeData(
      useMaterial3: true,
      scaffoldBackgroundColor: LyColors.alabaster,
      colorScheme: ColorScheme.fromSeed(
        seedColor: LyColors.espresso,
        primary: LyColors.espresso,
        onPrimary: LyColors.alabaster,
        secondary: LyColors.champagneBrass,
        onSecondary: LyColors.espressoDark,
        tertiary: LyColors.dustyRose,
        surface: LyColors.pureWhite,
        onSurface: LyColors.espresso,
      ),
      textTheme: baseText.copyWith(
        displaySmall: GoogleFonts.cormorantGaramond(
          fontSize: 32,
          fontWeight: FontWeight.w600,
          color: LyColors.espresso,
        ),
        headlineSmall: GoogleFonts.cormorantGaramond(
          fontSize: 24,
          fontWeight: FontWeight.w700,
          color: LyColors.espresso,
        ),
        titleLarge: GoogleFonts.cormorantGaramond(
          fontSize: 21,
          fontWeight: FontWeight.w700,
          color: LyColors.espresso,
        ),
        titleMedium: GoogleFonts.plusJakartaSans(
          fontSize: 15,
          fontWeight: FontWeight.w600,
          color: LyColors.espresso,
        ),
        bodyMedium: GoogleFonts.plusJakartaSans(
          fontSize: 13.5,
          color: LyColors.espresso,
        ),
        bodySmall: GoogleFonts.plusJakartaSans(
          fontSize: 12,
          color: LyColors.espressoMuted,
        ),
      ),
      cardTheme: CardThemeData(
        color: LyColors.pureWhite,
        elevation: 0,
        shadowColor: LyColors.espresso.withValues(alpha: 0.06),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(18),
          side: BorderSide(color: LyColors.oakBorder),
        ),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: LyColors.alabaster,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(22),
          side: BorderSide(color: LyColors.oakBorder),
        ),
      ),
      snackBarTheme: SnackBarThemeData(
        backgroundColor: LyColors.espressoDark,
        contentTextStyle: GoogleFonts.plusJakartaSans(
          color: LyColors.alabaster,
          fontSize: 13,
          fontWeight: FontWeight.w500,
        ),
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
          side: BorderSide(color: LyColors.champagneBrass.withValues(alpha: 0.5)),
        ),
      ),
      switchTheme: SwitchThemeData(
        thumbColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) return LyColors.alabaster;
          return LyColors.espressoMuted;
        }),
        trackColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) return LyColors.espresso;
          return LyColors.warmCanvas;
        }),
        trackOutlineColor: WidgetStatePropertyAll(LyColors.oakBorder),
      ),
      segmentedButtonTheme: SegmentedButtonThemeData(
        style: ButtonStyle(
          backgroundColor: WidgetStateProperty.resolveWith((states) {
            if (states.contains(WidgetState.selected)) return LyColors.espresso;
            return LyColors.pureWhite;
          }),
          foregroundColor: WidgetStateProperty.resolveWith((states) {
            if (states.contains(WidgetState.selected)) return LyColors.alabaster;
            return LyColors.espresso;
          }),
          side: WidgetStatePropertyAll(BorderSide(color: LyColors.oakBorder)),
          shape: WidgetStatePropertyAll(
            RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
          ),
          textStyle: WidgetStatePropertyAll(
            GoogleFonts.plusJakartaSans(fontSize: 12.5, fontWeight: FontWeight.w600),
          ),
        ),
      ),
      chipTheme: ChipThemeData(
        backgroundColor: LyColors.pureWhite,
        selectedColor: LyColors.espresso,
        checkmarkColor: LyColors.champagneBrass,
        side: BorderSide(color: LyColors.oakBorder),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        labelStyle: GoogleFonts.plusJakartaSans(
          fontSize: 12.5,
          fontWeight: FontWeight.w600,
          color: LyColors.espresso,
        ),
        secondaryLabelStyle: GoogleFonts.plusJakartaSans(
          fontSize: 12.5,
          fontWeight: FontWeight.w600,
          color: LyColors.alabaster,
        ),
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          backgroundColor: LyColors.espresso,
          foregroundColor: LyColors.alabaster,
          disabledBackgroundColor: LyColors.lightOak,
          disabledForegroundColor: LyColors.espressoMuted,
          minimumSize: Size(44, 46),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
          ),
          elevation: 0,
          textStyle: GoogleFonts.plusJakartaSans(
            fontWeight: FontWeight.w600,
            fontSize: 13.5,
          ),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: LyColors.espresso,
          backgroundColor: LyColors.pureWhite,
          minimumSize: Size(44, 44),
          side: BorderSide(color: LyColors.oakBorder),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
          ),
          textStyle: GoogleFonts.plusJakartaSans(
            fontWeight: FontWeight.w600,
            fontSize: 13,
          ),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          foregroundColor: LyColors.espresso,
          textStyle: GoogleFonts.plusJakartaSans(
            fontWeight: FontWeight.w700,
            fontSize: 13,
          ),
        ),
      ),
      dividerTheme: DividerThemeData(
        color: LyColors.oakBorder,
        thickness: 1,
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: LyColors.pureWhite,
        contentPadding: EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide(color: LyColors.oakBorder),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide(color: LyColors.oakBorder),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide(color: LyColors.champagneBrass, width: 1.6),
        ),
        labelStyle: GoogleFonts.plusJakartaSans(
          color: LyColors.espressoMuted,
          fontSize: 13,
        ),
        hintStyle: GoogleFonts.plusJakartaSans(
          color: LyColors.espressoMuted.withValues(alpha: 0.7),
          fontSize: 13,
        ),
      ),
    );
  }
}
