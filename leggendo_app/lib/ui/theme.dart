import 'dart:io' show Platform;

import 'package:flutter/material.dart';

class Palette {
  static const terracotta = Color(0xFFC4553A);
  static const olive = Color(0xFF5C6B3C);

  /// Olive éclairci : l'olive de base est illisible sur fond sombre.
  static const oliveLight = Color(0xFFA9BC7E);
  static const cream = Color(0xFFFBF7F0);
  static const ink = Color(0xFF2B2420);
  static const night = Color(0xFF17140F);
  static const highlight = Color(0xFFF6D9A8);

  static const levelColors = {
    'A1': Color(0xFF6BA368),
    'A2': Color(0xFF4F9A7A),
    'B1': Color(0xFF3D85A8),
    'B2': Color(0xFF5865B0),
    'C1': Color(0xFF9A5BA8),
    'C2': Color(0xFFB2486A),
  };
}

/// Police de lecture : sérif système (Georgia sur iOS, Noto Serif sur Android).
String get readingFont => Platform.isIOS ? 'Georgia' : 'serif';

ThemeData buildTheme(Brightness b) {
  final dark = b == Brightness.dark;
  final scheme = ColorScheme.fromSeed(
    seedColor: Palette.terracotta,
    brightness: b,
    primary: dark ? const Color(0xFFE88A6F) : Palette.terracotta,
    secondary: dark ? Palette.oliveLight : Palette.olive,
    surface: dark ? Palette.night : Palette.cream,
  );
  return ThemeData(
    useMaterial3: true,
    colorScheme: scheme,
    scaffoldBackgroundColor: scheme.surface,
    appBarTheme: AppBarTheme(
      backgroundColor: scheme.surface,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      centerTitle: false,
      titleTextStyle: TextStyle(
        fontFamily: readingFont,
        fontSize: 22,
        fontWeight: FontWeight.w600,
        color: scheme.onSurface,
      ),
    ),
    cardTheme: CardThemeData(
      elevation: 0,
      color: dark ? const Color(0xFF221E18) : Colors.white,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(color: scheme.outlineVariant.withValues(alpha: 0.5)),
      ),
      margin: EdgeInsets.zero,
    ),
    chipTheme: ChipThemeData(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      side: BorderSide(color: scheme.outlineVariant),
    ),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: dark ? const Color(0xFF1E1A15) : Colors.white,
      indicatorColor: scheme.primary.withValues(alpha: 0.15),
    ),
  );
}

class LevelBadge extends StatelessWidget {
  final String level;
  final bool small;
  const LevelBadge(this.level, {super.key, this.small = false});

  @override
  Widget build(BuildContext context) {
    final c = Palette.levelColors[level] ?? Colors.grey;
    return Container(
      padding: EdgeInsets.symmetric(
        horizontal: small ? 6 : 8,
        vertical: small ? 1 : 3,
      ),
      decoration: BoxDecoration(
        color: c.withValues(alpha: 0.15),
        borderRadius: BorderRadius.circular(6),
      ),
      child: Text(
        level,
        style: TextStyle(
          color: c,
          fontWeight: FontWeight.w700,
          fontSize: small ? 11 : 12,
        ),
      ),
    );
  }
}
