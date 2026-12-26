import 'package:material_ui/material_ui.dart';

const Color brandBlue = Color(0xFF005BAA);
const Color brandRed = Color(0xFFED1C24);

ThemeData buildTheme() => ThemeData(
      colorScheme: ColorScheme.fromSeed(seedColor: brandBlue),
      useMaterial3: true,
      appBarTheme: const AppBarTheme(
        backgroundColor: brandBlue,
        foregroundColor: Colors.white,
        centerTitle: false,
      ),
      inputDecorationTheme: InputDecorationTheme(
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
        isDense: true,
      ),
    );
