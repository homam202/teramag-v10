import 'package:flutter/material.dart';

/// TerraMag palette: Deep Navy #0B132B, Cyan #00E5FF, Gold #FFD700.
class TM {
  static const navy = Color(0xFF0B132B);
  static const navySurface = Color(0xFF1C2541);
  static const navyDeep = Color(0xFF070D1F);
  static const cyan = Color(0xFF00E5FF);
  static const gold = Color(0xFFFFD700);
  static const hot = Color(0xFFFF1744);
  static const grey = Color(0xFF8A94A6);
}

ThemeData terraMagTheme() {
  const scheme = ColorScheme.dark(
    primary: TM.cyan,
    onPrimary: TM.navy,
    secondary: TM.gold,
    surface: TM.navySurface,
    error: TM.hot,
  );
  return ThemeData(
    useMaterial3: true,
    colorScheme: scheme,
    scaffoldBackgroundColor: TM.navy,
    appBarTheme: const AppBarTheme(backgroundColor: TM.navy, elevation: 0),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: TM.navySurface,
      indicatorColor: TM.cyan.withOpacity(0.2),
      labelTextStyle: const WidgetStatePropertyAll(
        TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
      ),
    ),
    cardTheme: CardThemeData(
      color: TM.navySurface.withOpacity(0.92),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
    ),
    textTheme: const TextTheme(
      displayLarge: TextStyle(fontSize: 96, fontWeight: FontWeight.w800, color: Colors.white),
    ),
  );
}
