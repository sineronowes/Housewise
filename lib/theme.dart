import 'package:flutter/material.dart';

import 'state.dart';

/// Colours of the Housewise look: deep navy, brushed gold, cyan glow.
class Hw {
  static const Color bg = Color(0xFF070D1A);
  static const Color surface = Color(0xFF0F1A2E);
  static const Color surfaceHi = Color(0xFF16243D);
  static const Color gold = Color(0xFFD9B36B);
  static const Color goldDeep = Color(0xFFA9792A);
  static const Color cyan = Color(0xFF35D0F0);
  static const Color amber = Color(0xFFF0A24B);
  static const Color green = Color(0xFF3DDC97);
  static const Color red = Color(0xFFFF6B6B);
  static const Color violet = Color(0xFFA78BFA);
  static const Color purple = Color(0xFFC08BFF); // bright, shining purple for text
  static const Color iconWhite = Color(0xFFC3CCDD); // soft 'dark white' for icons
  static const Color text = Color(0xFFE8EDF7);
  static const Color muted = Color(0xFF93A0B8);
  static const Color line = Color(0x44D9B36B);
  static const Color navBar = Color(0xFF0A1325);
}

ThemeData buildTheme() {
  const scheme = ColorScheme.dark(
    primary: Hw.gold,
    onPrimary: Color(0xFF1B1405),
    primaryContainer: Color(0xFF3A2D12),
    onPrimaryContainer: Color(0xFFF3DDA8),
    secondary: Hw.cyan,
    onSecondary: Color(0xFF04222B),
    secondaryContainer: Color(0xFF0E3340),
    onSecondaryContainer: Color(0xFFBDEFFB),
    tertiary: Hw.amber,
    onTertiary: Color(0xFF2B1704),
    tertiaryContainer: Color(0xFF3B2A12),
    onTertiaryContainer: Color(0xFFFFDDB0),
    error: Hw.red,
    surface: Hw.bg,
    onSurface: Hw.text,
    onSurfaceVariant: Hw.muted,
    outline: Color(0xFF3A4B69),
    outlineVariant: Color(0xFF22304A),
    surfaceContainerLowest: Hw.bg,
    surfaceContainerLow: Hw.surface,
    surfaceContainer: Hw.surface,
    surfaceContainerHigh: Hw.surfaceHi,
    surfaceContainerHighest: Hw.surfaceHi,
  );
  return ThemeData(
    useMaterial3: true,
    colorScheme: scheme,
    brightness: Brightness.dark,
    scaffoldBackgroundColor: Hw.bg,
    appBarTheme: const AppBarTheme(
      backgroundColor: Hw.bg,
      foregroundColor: Hw.text,
      elevation: 0,
      scrolledUnderElevation: 0,
      titleTextStyle: TextStyle(
        fontFamily: 'Poppins',
        color: Hw.gold,
        fontSize: 21,
        fontWeight: FontWeight.w700,
        letterSpacing: 0.3,
        shadows: [Shadow(color: Colors.black87, blurRadius: 6, offset: Offset(0, 2))],
      ),
    ),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: Hw.navBar,
      indicatorColor: Colors.transparent,
      iconTheme: WidgetStateProperty.resolveWith(
        (s) => IconThemeData(
          color: s.contains(WidgetState.selected) ? Hw.cyan : Hw.muted,
        ),
      ),
      labelTextStyle: WidgetStateProperty.resolveWith(
        (s) => TextStyle(
          fontSize: 10.5,
          fontWeight: s.contains(WidgetState.selected) ? FontWeight.w700 : FontWeight.w500,
          color: s.contains(WidgetState.selected) ? Hw.cyan : Hw.muted,
        ),
      ),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: Hw.surface,
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: const BorderSide(color: Color(0xFF2A3A57)),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: const BorderSide(color: Color(0xFF2A3A57)),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: const BorderSide(color: Hw.gold, width: 1.6),
      ),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: Hw.gold,
        foregroundColor: const Color(0xFF1B1405),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
      ),
    ),
    floatingActionButtonTheme: const FloatingActionButtonThemeData(
      backgroundColor: Hw.gold,
      foregroundColor: Color(0xFF1B1405),
    ),
    snackBarTheme: const SnackBarThemeData(
      backgroundColor: Hw.surfaceHi,
      contentTextStyle: TextStyle(color: Hw.text),
      behavior: SnackBarBehavior.floating,
    ),
    cardTheme: CardThemeData(
      color: Hw.surface,
      elevation: 8,
      shadowColor: Colors.black,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(18),
        side: BorderSide(color: Hw.gold.withAlpha(50)),
      ),
    ),
    dividerColor: const Color(0xFF22304A),
  );
}

/// Raised glass panel with layered shadows, used across the app.
BoxDecoration glassBox({Color? glow, double radius = 20}) {
  final g = glow ?? Hw.gold;
  return BoxDecoration(
    gradient: const LinearGradient(
      colors: [Color(0xFF1F3459), Color(0xFF0F1B33), Color(0xFF0A1222)],
      stops: [0.0, 0.55, 1.0],
      begin: Alignment.topLeft,
      end: Alignment.bottomRight,
    ),
    borderRadius: BorderRadius.circular(radius),
    border: Border.all(color: g.withAlpha(120), width: 1.2),
    boxShadow: [
      BoxShadow(
        color: Colors.black.withAlpha(180),
        blurRadius: 22,
        offset: const Offset(0, 12),
      ),
      BoxShadow(
        color: g.withAlpha(48),
        blurRadius: 20,
        spreadRadius: -3,
        offset: const Offset(0, 5),
      ),
    ],
  );
}

/// Soft light on the top edge, makes a panel look raised.
BoxDecoration glassShine({double radius = 20}) {
  return BoxDecoration(
    borderRadius: BorderRadius.circular(radius),
    gradient: LinearGradient(
      begin: Alignment.topCenter,
      end: Alignment.bottomCenter,
      colors: [Colors.white.withAlpha(30), Colors.white.withAlpha(0)],
      stops: const [0.0, 0.4],
    ),
  );
}

/// A raised, glowing panel.
class GlassCard extends StatelessWidget {
  final Widget child;
  final Color? glow;
  final double radius;
  final EdgeInsetsGeometry padding;
  const GlassCard({
    super.key,
    required this.child,
    this.glow,
    this.radius = 20,
    this.padding = const EdgeInsets.all(16),
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: glassBox(glow: glow, radius: radius),
      foregroundDecoration: glassShine(radius: radius),
      padding: padding,
      child: child,
    );
  }
}


/// Heading text style (Poppins). Letter spacing is skipped for Urdu so letters stay joined.
TextStyle hwTitle({double size = 18, Color color = Hw.text}) => TextStyle(
      fontFamily: 'Poppins',
      fontWeight: FontWeight.w700,
      fontSize: size,
      color: color,
      letterSpacing: app.lang == 'en' ? 0.3 : 0,
    );

/// Text filled with a gradient and a soft drop shadow, for big titles.
class GradientText extends StatelessWidget {
  final String text;
  final TextStyle style;
  final List<Color> colors;
  final TextAlign? align;
  const GradientText(
    this.text, {
    super.key,
    required this.style,
    this.colors = const [Color(0xFFFBE3A6), Color(0xFFD9B36B), Color(0xFFA9792B)],
    this.align,
  });

  @override
  Widget build(BuildContext context) {
    return ShaderMask(
      blendMode: BlendMode.srcIn,
      shaderCallback: (r) => LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: colors,
      ).createShader(Rect.fromLTWH(0, 0, r.width, r.height)),
      child: Text(
        text,
        textAlign: align,
        style: style.copyWith(
          color: Colors.white,
          shadows: const [
            Shadow(color: Colors.black87, blurRadius: 8, offset: Offset(0, 4)),
            Shadow(color: Color(0x66D9B36B), blurRadius: 18),
          ],
        ),
      ),
    );
  }
}
