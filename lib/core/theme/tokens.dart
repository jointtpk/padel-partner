import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

// ─── Color palette ───────────────────────────────────────────────────────────
class AppColors {
  AppColors._();

  // Softened from the original neon set: same blue and lime family, with less
  // saturation so large areas are easier on the eyes.
  static const blue900 = Color(0xFF1B2A5E);
  static const blue850 = Color(0xFF2A4390); // lower end of the dark headers
  static const blue800 = Color(0xFF3157C9);
  static const blue700 = Color(0xFF4470E0);
  static const blue500 = Color(0xFF6A8FF2);
  static const blue200 = Color(0xFFC5D2FA);
  static const blue50  = Color(0xFFEDF1FE);

  static const ball     = Color(0xFFD4EE62); // tennis-ball lime
  static const ballSoft = Color(0xFFEEF8BE);
  static const ballDeep = Color(0xFFABCB3A);

  static const ink   = Color(0xFF18213F);
  static const paper = Color(0xFFF6F7FA);
  static const mist  = Color(0xFFE6E9F1);
  static const line  = Color(0x1F18213F); // ink at 12%

  static const success = Color(0xFF14805C);
  static const warn    = Color(0xFFF7B84B);
  static const hot     = Color(0xFFCB472E); // 4.5:1 with white, both ways
  static const hotSoft = Color(0xFFFF9A84); // the same warning color on dark blue
}

// ─── Typography ──────────────────────────────────────────────────────────────
class AppFonts {
  AppFonts._();

  // Screens pass their design size; these steps make all text larger in one
  // place. Small text grows the most because it was the hardest to read.
  static double _displaySize(double s) => s + 3;
  static double _bodySize(double s) => s < 15 ? s + 3.5 : s + 3;
  static double _labelSize(double s) => s < 9.5 ? 13.5 : s + 4; // never under 13.5

  /// Lifts faded text to a readable strength. Nearly invisible text is left
  /// alone, because that is a deliberate fade.
  static Color _readable(Color c) {
    // Light text sits on mid blues as well as navy, so it needs more.
    final floor = c.computeLuminance() > 0.5 ? 0.82 : 0.70;
    return c.opacity >= 0.30 && c.opacity < floor ? c.withOpacity(floor) : c;
  }

  /// Headings, names and prices.
  static TextStyle display(
    double size, {
    Color color = AppColors.ink,
    double? letterSpacing,
    double? height,
    FontWeight weight = FontWeight.w800,
  }) =>
      GoogleFonts.plusJakartaSans(
        fontSize: _displaySize(size),
        color: _readable(color),
        wordSpacing: size * 0.08,
        // Screens ask for the tight spacing Archivo Black needed; this face
        // reads better with half of it.
        letterSpacing: letterSpacing == null
            ? size * -0.01
            : (letterSpacing < 0 ? letterSpacing / 2 : letterSpacing),
        height: height,
        fontWeight: weight,
      );

  static TextStyle body(
    double size, {
    Color color = AppColors.ink,
    FontWeight weight = FontWeight.w400,
    double? height,
    double? letterSpacing,
  }) =>
      GoogleFonts.inter(
        fontSize: _bodySize(size),
        color: _readable(color),
        fontWeight: weight,
        height: height,
        letterSpacing: letterSpacing,
      );

  /// Small labels and captions. Named for the monospace font it used to be.
  static TextStyle mono(
    double size, {
    Color color = AppColors.ink,
    FontWeight weight = FontWeight.w500,
    double? letterSpacing,
  }) =>
      GoogleFonts.inter(
        fontSize: _labelSize(size),
        color: _readable(color),
        fontWeight: weight,
        letterSpacing: letterSpacing ?? size * 0.01,
      );

  /// The logo keeps its own typeface and exact size.
  static TextStyle logo(double size, {required Color color, double? letterSpacing}) =>
      GoogleFonts.archivoBlack(
        fontSize: size,
        color: color,
        letterSpacing: letterSpacing,
      );
}

// ─── 5-tier level system ─────────────────────────────────────────────────────
class AppLevel {
  const AppLevel({
    required this.tier,
    required this.key,
    required this.label,
    required this.rangeMin,
    required this.rangeMax,
    required this.color,
    required this.fg,
    required this.desc,
  });

  final int tier;
  final String key;
  final String label;
  final double rangeMin;
  final double rangeMax;
  final Color color;
  final Color fg;
  final String desc;
}

const kLevels = <AppLevel>[
  AppLevel(
    tier: 1, key: 'rookie', label: 'Rookie',
    rangeMin: 0, rangeMax: 1.5,
    color: Color(0xFFB9E6FF), fg: AppColors.blue900,
    desc: 'Brand new. Learning paddle grip + serve basics.',
  ),
  AppLevel(
    tier: 2, key: 'amateur', label: 'Amateur',
    rangeMin: 1.5, rangeMax: 2.5,
    color: Color(0xFFC6FF9C), fg: AppColors.ink,
    desc: 'Rallies for a few shots. Working on consistency.',
  ),
  AppLevel(
    tier: 3, key: 'regular', label: 'Regular',
    rangeMin: 2.5, rangeMax: 3.5,
    color: AppColors.ball, fg: AppColors.ink,
    desc: 'Solid play, reads the court, chooses shots.',
  ),
  AppLevel(
    tier: 4, key: 'pro', label: 'Pro',
    rangeMin: 3.5, rangeMax: 4.5,
    color: AppColors.warn, fg: AppColors.ink,
    desc: 'Strategic, sharp footwork, controls the net.',
  ),
  AppLevel(
    tier: 5, key: 'elite', label: 'Elite',
    rangeMin: 4.5, rangeMax: 10,
    color: AppColors.hot, fg: Colors.white,
    desc: 'Tournament-grade. Smashes, viboras, bandejas.',
  ),
];

AppLevel levelForRating(double r) =>
    kLevels.firstWhere(
      (l) => r >= l.rangeMin && r < l.rangeMax,
      orElse: () => kLevels[2],
    );

AppLevel levelByKey(String k) =>
    kLevels.firstWhere((l) => l.key == k, orElse: () => kLevels[2]);

// ─── Design constants ─────────────────────────────────────────────────────────
const kBorderRadius = 16.0;
const kBorderRadiusLg = 22.0;
const kBorderRadiusPill = 999.0;
const kScreenPadding = 20.0;
const kNavHeight = 80.0; // height of floating nav bar + safe area
