import 'package:flutter/material.dart';

class AgriTheme {
  static const green = Color(0xFF087B2B);
  static const darkGreen = Color(0xFF005C24);
  static const paleGreen = Color(0xFFE8F5E9);
  static const background = Color(0xFFF7FAF7);
  static const warning = Color(0xFFF59E0B);
  static const error = Color(0xFFDC2626);
  static const ink = Color(0xFF17251C);
  static const muted = Color(0xFF65746A);
  static const border = Color(0xFFE1E9E3);
  static ThemeData get light => ThemeData(
      useMaterial3: true,
      colorScheme:
          ColorScheme.fromSeed(seedColor: green, surface: Colors.white),
      scaffoldBackgroundColor: Colors.transparent,
      dividerTheme: const DividerThemeData(color: border, thickness: 1),
      tooltipTheme:
          const TooltipThemeData(waitDuration: Duration(milliseconds: 350)),
      snackBarTheme: SnackBarThemeData(
          behavior: SnackBarBehavior.floating,
          backgroundColor: ink,
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(12))),
      progressIndicatorTheme: const ProgressIndicatorThemeData(color: green),
      listTileTheme: const ListTileThemeData(
          contentPadding: EdgeInsets.symmetric(horizontal: 18, vertical: 4),
          iconColor: darkGreen),
      outlinedButtonTheme: OutlinedButtonThemeData(
          style: OutlinedButton.styleFrom(
              minimumSize: const Size(0, 48),
              side: const BorderSide(color: border),
              shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14)))),
      textButtonTheme: TextButtonThemeData(
          style: TextButton.styleFrom(
              foregroundColor: darkGreen, minimumSize: const Size(0, 44))),
      chipTheme: ChipThemeData(
          side: const BorderSide(color: border),
          selectedColor: paleGreen,
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(12))),
      appBarTheme: const AppBarTheme(
          backgroundColor: Colors.transparent,
          surfaceTintColor: Colors.transparent,
          scrolledUnderElevation: 0,
          foregroundColor: ink,
          elevation: 0,
          centerTitle: false),
      cardTheme: CardThemeData(
          color: Colors.white,
          elevation: 0,
          shadowColor: const Color(0x15005C24),
          margin: const EdgeInsets.symmetric(vertical: 5),
          shape: RoundedRectangleBorder(
              side: const BorderSide(color: border),
              borderRadius: BorderRadius.circular(20))),
      filledButtonTheme: FilledButtonThemeData(
          style: FilledButton.styleFrom(
              backgroundColor: darkGreen,
              foregroundColor: Colors.white,
              minimumSize: const Size(0, 50),
              shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(15)))),
      navigationBarTheme: NavigationBarThemeData(
          backgroundColor: Colors.white,
          elevation: 4,
          indicatorColor: paleGreen,
          labelTextStyle: WidgetStateProperty.all(const TextStyle(fontSize: 11, fontWeight: FontWeight.w600))),
      textTheme: const TextTheme(headlineSmall: TextStyle(fontWeight: FontWeight.w800, color: ink), titleLarge: TextStyle(fontWeight: FontWeight.w800, color: ink), titleMedium: TextStyle(fontWeight: FontWeight.w700, color: ink)),
      inputDecorationTheme: InputDecorationTheme(filled: true, fillColor: Colors.white, border: OutlineInputBorder(borderRadius: BorderRadius.circular(18)), enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(18), borderSide: const BorderSide(color: Color(0xFFBDD2C3))), contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 15)));
}
