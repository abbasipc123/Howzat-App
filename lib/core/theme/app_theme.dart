import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Same accent palettes as the Kotlin app.
enum Palette {
  lime('Lime', Color(0xFFC4FF4D)),
  pitchGreen('Pitch Green', Color(0xFF04BF49)),
  sunsetOrange('Sunset Orange', Color(0xFFFF914D)),
  royalPurple('Royal Purple', Color(0xFFB99AFF)),
  crimsonRed('Crimson Red', Color(0xFFFF6474)),
  electricCyan('Electric Cyan', Color(0xFF42E8FF)),
  amberGold('Amber Gold', Color(0xFFFFC857)),
  hotPink('Hot Pink', Color(0xFFFF66B5)),
  turquoise('Turquoise', Color(0xFF42E6D0)),
  iceBlue('Ice Blue', Color(0xFF9BD2FF)),
  coral('Coral', Color(0xFFFF8978)),
  white('White', Color(0xFFFFFFFF));

  const Palette(this.label, this.color);
  final String label;
  final Color color;
}

// Dark tokens, taken 1:1 from Color.kt
class Tok {
  static const bg = Color(0xFF080B05);
  static const bgTop = Color(0xFF0D1208);
  static const bgBottom = Color(0xFF050604);
  static const surface = Color(0xFF0E0E0E);
  static const raised = Color(0xFF151515);
  static const highest = Color(0xFF1D1D1D);
  static const text = Color(0xFFF8FAFC);
  static const muted = Color(0xFFB0B0B0);
  static const outline = Color(0xFF2C2C2C);
  static const outlineSubtle = Color(0xFF1E1E1E);
  static const slate = Color(0xFF4E6475);
  static const gold = Color(0xFFFFB84B);
  static const danger = Color(0xFFFF5C6A);
  static const onPrimary = Color(0xFF0A1A05);
}

/// Extra semantic colours that Material's ColorScheme has no slot for.
@immutable
class HowzatColors extends ThemeExtension<HowzatColors> {
  const HowzatColors({
    required this.gold,
    required this.danger,
    required this.success,
    required this.raised,
    required this.gradientTop,
    required this.gradientBottom,
  });
  final Color gold, danger, success, raised, gradientTop, gradientBottom;

  @override
  HowzatColors copyWith({Color? gold, Color? danger, Color? success, Color? raised, Color? gradientTop, Color? gradientBottom}) =>
      HowzatColors(
        gold: gold ?? this.gold,
        danger: danger ?? this.danger,
        success: success ?? this.success,
        raised: raised ?? this.raised,
        gradientTop: gradientTop ?? this.gradientTop,
        gradientBottom: gradientBottom ?? this.gradientBottom,
      );

  @override
  HowzatColors lerp(ThemeExtension<HowzatColors>? other, double t) {
    if (other is! HowzatColors) return this;
    return HowzatColors(
      gold: Color.lerp(gold, other.gold, t)!,
      danger: Color.lerp(danger, other.danger, t)!,
      success: Color.lerp(success, other.success, t)!,
      raised: Color.lerp(raised, other.raised, t)!,
      gradientTop: Color.lerp(gradientTop, other.gradientTop, t)!,
      gradientBottom: Color.lerp(gradientBottom, other.gradientBottom, t)!,
    );
  }
}

extension HowzatTheme on BuildContext {
  ColorScheme get cs => Theme.of(this).colorScheme;
  HowzatColors get hz => Theme.of(this).extension<HowzatColors>()!;
  TextTheme get tt => Theme.of(this).textTheme;
  bool get isDark => Theme.of(this).brightness == Brightness.dark;
}

TextTheme _textTheme(Color on, Color muted) {
  TextStyle s(double size, FontWeight w, {double ls = 0, double h = 1.3, Color? c}) =>
      TextStyle(fontSize: size, fontWeight: w, letterSpacing: ls, height: h, color: c ?? on);
  return TextTheme(
    displayLarge: s(52, FontWeight.w800, ls: -2),
    displayMedium: s(42, FontWeight.w800, ls: -1.4),
    displaySmall: s(34, FontWeight.w700, ls: -0.8),
    headlineLarge: s(30, FontWeight.w700, ls: -0.6),
    headlineMedium: s(26, FontWeight.w700, ls: -0.4),
    headlineSmall: s(22, FontWeight.w600, ls: -0.2),
    titleLarge: s(20, FontWeight.w600, ls: -0.1),
    titleMedium: s(16, FontWeight.w600),
    titleSmall: s(14, FontWeight.w600),
    bodyLarge: s(16, FontWeight.w400, h: 1.5),
    bodyMedium: s(14, FontWeight.w400, h: 1.45),
    bodySmall: s(12, FontWeight.w400, h: 1.4, c: muted),
    labelLarge: s(13, FontWeight.w600, ls: 0.1),
    labelMedium: s(11, FontWeight.w600, ls: 0.4, c: muted),
    labelSmall: s(10, FontWeight.w700, ls: 0.8, c: muted),
  );
}

ThemeData buildTheme(Palette palette, Brightness brightness) {
  final dark = brightness == Brightness.dark;
  final accent = dark
      ? palette.color
      : (palette == Palette.white
          ? const Color(0xFF111111)
          : HSLColor.fromColor(palette.color).withLightness(0.34).withSaturation(0.75).toColor());
  final onAccent = accent.computeLuminance() > 0.4 ? Tok.onPrimary : Colors.white;

  final bg = dark ? Tok.bg : const Color(0xFFF5F6F1);
  final surface = dark ? Tok.surface : Colors.white;
  final raised = dark ? Tok.raised : const Color(0xFFF0F1EB);
  final highest = dark ? Tok.highest : const Color(0xFFE6E8E0);
  final on = dark ? Tok.text : const Color(0xFF12150D);
  final muted = dark ? Tok.muted : const Color(0xFF5E6354);
  final outline = dark ? Tok.outline : const Color(0xFFD9DCD0);
  final outlineSubtle = dark ? Tok.outlineSubtle : const Color(0xFFE7E9E0);

  final scheme = ColorScheme(
    brightness: brightness,
    primary: accent,
    onPrimary: onAccent,
    primaryContainer: dark ? const Color(0xFF182B34) : accent.withOpacity(0.14),
    onPrimaryContainer: dark ? Colors.white : on,
    secondary: Tok.slate,
    onSecondary: Colors.white,
    tertiary: Tok.gold,
    onTertiary: const Color(0xFF14100A),
    error: Tok.danger,
    onError: const Color(0xFF1A0508),
    errorContainer: dark ? const Color(0xFF3D1318) : const Color(0xFFFFE1E4),
    onErrorContainer: dark ? const Color(0xFFFFDDE0) : const Color(0xFF5C0A14),
    surface: surface,
    onSurface: on,
    onSurfaceVariant: muted,
    surfaceContainerLowest: bg,
    surfaceContainerLow: surface,
    surfaceContainer: raised,
    surfaceContainerHigh: highest,
    surfaceContainerHighest: highest,
    outline: outline,
    outlineVariant: outlineSubtle,
  );

  final tt = _textTheme(on, muted);
  return ThemeData(
    useMaterial3: true,
    brightness: brightness,
    colorScheme: scheme,
    scaffoldBackgroundColor: Colors.transparent,
    canvasColor: bg,
    textTheme: tt,
    splashFactory: InkSparkle.splashFactory,
    extensions: [
      HowzatColors(
        gold: Tok.gold,
        danger: Tok.danger,
        success: dark ? const Color(0xFF4ADE80) : const Color(0xFF15803D),
        raised: raised,
        gradientTop: dark ? Tok.bgTop : const Color(0xFFFBFCF7),
        gradientBottom: dark ? Tok.bgBottom : const Color(0xFFEDEFE6),
      ),
    ],
    appBarTheme: AppBarTheme(
      backgroundColor: Colors.transparent,
      elevation: 0,
      scrolledUnderElevation: 0,
      centerTitle: false,
      titleTextStyle: tt.titleLarge,
      foregroundColor: on,
    ),
    cardTheme: CardThemeData(
      color: surface,
      elevation: 0,
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20), side: BorderSide(color: outlineSubtle)),
    ),
    dividerTheme: DividerThemeData(color: outlineSubtle, space: 1, thickness: 1),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: raised,
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      border: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide(color: outlineSubtle)),
      enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide(color: outlineSubtle)),
      focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide(color: accent, width: 1.5)),
      labelStyle: TextStyle(color: muted),
      hintStyle: TextStyle(color: muted.withOpacity(0.7)),
    ),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: Colors.transparent,
      indicatorColor: accent.withOpacity(dark ? 0.16 : 0.14),
      height: 68,
      labelTextStyle: WidgetStateProperty.resolveWith((s) => TextStyle(
            fontSize: 11,
            fontWeight: s.contains(WidgetState.selected) ? FontWeight.w700 : FontWeight.w500,
            color: s.contains(WidgetState.selected) ? accent : muted,
          )),
      iconTheme: WidgetStateProperty.resolveWith(
          (s) => IconThemeData(color: s.contains(WidgetState.selected) ? accent : muted, size: 24)),
    ),
    bottomSheetTheme: BottomSheetThemeData(
      backgroundColor: dark ? Tok.surface : Colors.white,
      surfaceTintColor: Colors.transparent,
      showDragHandle: true,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(28))),
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: dark ? Tok.surface : Colors.white,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
    ),
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      backgroundColor: highest,
      contentTextStyle: TextStyle(color: on),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
    ),
    switchTheme: SwitchThemeData(
      thumbColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.selected) ? onAccent : muted),
      trackColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.selected) ? accent : highest),
      trackOutlineColor: WidgetStateProperty.all(Colors.transparent),
    ),
    chipTheme: ChipThemeData(
      backgroundColor: raised,
      selectedColor: accent.withOpacity(0.18),
      side: BorderSide(color: outlineSubtle),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      labelStyle: TextStyle(color: on, fontWeight: FontWeight.w600, fontSize: 13),
    ),
  );
}

/// Palette + light/dark/system choice, saved on the phone.
class ThemeController extends ChangeNotifier {
  ThemeController(this._prefs) {
    final p = _prefs.getString('palette');
    palette = Palette.values.firstWhere((e) => e.name == p, orElse: () => Palette.lime);
    final m = _prefs.getString('mode');
    mode = ThemeMode.values.firstWhere((e) => e.name == m, orElse: () => ThemeMode.dark);
  }
  final SharedPreferences _prefs;
  late Palette palette;
  late ThemeMode mode;

  void setPalette(Palette p) {
    palette = p;
    _prefs.setString('palette', p.name);
    notifyListeners();
  }

  void setMode(ThemeMode m) {
    mode = m;
    _prefs.setString('mode', m.name);
    notifyListeners();
  }
}
