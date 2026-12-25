import 'package:material_ui/material_ui.dart';
import 'package:lapak_jajanan/utils/app_page_transitions.dart';

class AppTheme {
  const AppTheme._();

  static const Color seedColor = Color(0xFF94452C);
  static const Color canvasColor = Color(0xFFFCF9F4);
  static const Color surfaceColor = Color(0xFFFFFFFF);
  static const Color borderColor = Color(0xFFEAE3D9);

  static ThemeData get light => ThemeData(
        useMaterial3: true,
        colorScheme: ColorScheme.fromSeed(
          seedColor: seedColor,
          brightness: Brightness.light,
        ),
        fontFamily: 'Plus Jakarta Sans',
        scaffoldBackgroundColor: canvasColor,
        appBarTheme: const AppBarTheme(
          centerTitle: false,
          backgroundColor: canvasColor,
          surfaceTintColor: Colors.transparent,
        ),
        cardTheme: CardThemeData(
          color: surfaceColor,
          elevation: 0,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(18),
            side: const BorderSide(color: borderColor),
          ),
        ),
        inputDecorationTheme: InputDecorationTheme(
          filled: true,
          fillColor: const Color(0xFFF6F3EE),
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(12),
            borderSide: BorderSide.none,
          ),
          contentPadding: const EdgeInsets.symmetric(
            horizontal: 14,
            vertical: 13,
          ),
        ),
        pageTransitionsTheme: const FadeScalePageTransitionsTheme(),
      );
}
