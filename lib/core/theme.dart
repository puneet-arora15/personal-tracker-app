import 'package:flutter/material.dart';

/// Palette from the web tracker.
class C {
  static const bg = Color(0xFF0A0A0A);
  static const card = Color(0xFF141414);
  static const border = Color(0xFF242424);
  static const border2 = Color(0xFF353535);
  static const dim = Color(0xFF6E6E6E);
  static const dim2 = Color(0xFF9C9C9C);
  static const text = Color(0xFFEDEDED);
  static const accent = Color(0xFFE8FF47);
  static const green = Color(0xFF47FF8A);
  static const amber = Color(0xFFFFB347);
  static const blue = Color(0xFF47C5FF);
  static const purple = Color(0xFFC47FFF);
  static const red = Color(0xFFFF4747);
}

/// Small numeric text with tabular figures.
TextStyle mono(
  double size, {
  Color color = C.text,
  FontWeight weight = FontWeight.w400,
  double spacing = 0.3,
}) => TextStyle(
  fontSize: size,
  color: color,
  fontWeight: weight,
  letterSpacing: spacing,
  fontFeatures: const [FontFeature.tabularFigures()],
);

ThemeData buildTheme() => ThemeData(
  brightness: Brightness.dark,
  useMaterial3: true,
  scaffoldBackgroundColor: C.bg,
  colorScheme: ColorScheme.fromSeed(
    seedColor: C.accent,
    brightness: Brightness.dark,
  ).copyWith(surface: C.bg, primary: C.accent),
  cardColor: C.card,
  dividerColor: C.border,
  navigationBarTheme: const NavigationBarThemeData(
    backgroundColor: C.card,
    indicatorColor: Color(0x33E8FF47),
  ),
);

/// Compact bordered input used for reps / weight / numbers.
InputDecoration compactField({String? hint, Color border = C.border2}) =>
    InputDecoration(
      isDense: true,
      hintText: hint,
      contentPadding: const EdgeInsets.symmetric(horizontal: 8, vertical: 9),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(5),
        borderSide: BorderSide(color: border),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(5),
        borderSide: const BorderSide(color: C.accent),
      ),
    );
