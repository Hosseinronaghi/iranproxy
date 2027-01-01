import 'package:material_ui/material_ui.dart';

const petrol = Color(0xff0a3439);
const lime = Color(0xffd0ef92);
const mint = Color(0xff87e2cc);

ThemeData iranTheme(Brightness brightness, {required bool desktop}) {
  final dark = brightness == Brightness.dark;
  final paper = dark ? const Color(0xff152b30) : Colors.white;
  final line = dark ? const Color(0xff284147) : const Color(0xffdeebe9);
  final scheme =
      ColorScheme.fromSeed(
        seedColor: const Color(0xff056b60),
        brightness: brightness,
      ).copyWith(
        primary: dark ? mint : const Color(0xff00695e),
        onPrimary: dark ? petrol : Colors.white,
        primaryContainer: dark
            ? const Color(0xff1d514e)
            : const Color(0xffd7f0e9),
        onPrimaryContainer: dark
            ? const Color(0xffc7faeb)
            : const Color(0xff014d46),
        surface: paper,
        onSurface: dark ? const Color(0xffe6f4f3) : const Color(0xff102f35),
        onSurfaceVariant: dark
            ? const Color(0xffaec6ca)
            : const Color(0xff516c70),
        outlineVariant: line,
      );
  final shape = RoundedRectangleBorder(
    borderRadius: BorderRadius.circular(desktop ? 10 : 15),
  );
  return ThemeData(
    useMaterial3: true,
    fontFamily: 'Vazirmatn',
    colorScheme: scheme,
    visualDensity: desktop ? VisualDensity.compact : VisualDensity.standard,
    scaffoldBackgroundColor: dark
        ? const Color(0xff0a1c21)
        : const Color(0xfff0f6f5),
    dividerColor: line,
    dividerTheme: DividerThemeData(color: line, space: 1),
    cardTheme: CardThemeData(
      color: paper,
      elevation: 0,
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(desktop ? 14 : 20),
        side: BorderSide(color: line),
      ),
    ),
    navigationBarTheme: NavigationBarThemeData(
      elevation: 0,
      height: 68,
      backgroundColor: paper,
      indicatorColor: dark
          ? lime.withValues(alpha: .21)
          : const Color(0xffe0f6b6),
      labelTextStyle: WidgetStateProperty.resolveWith(
        (states) => TextStyle(
          fontSize: 11.5,
          fontWeight: states.contains(WidgetState.selected)
              ? FontWeight.w800
              : FontWeight.w500,
          color: states.contains(WidgetState.selected)
              ? scheme.primary
              : scheme.onSurfaceVariant,
        ),
      ),
    ),
    inputDecorationTheme: InputDecorationThemeData(
      filled: true,
      fillColor: dark ? const Color(0xff203a40) : const Color(0xffe6f0ee),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(desktop ? 10 : 14),
        borderSide: BorderSide.none,
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(desktop ? 10 : 14),
        borderSide: BorderSide(color: scheme.primary, width: 1.6),
      ),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        shape: shape,
        padding: const EdgeInsets.symmetric(horizontal: 17, vertical: 14),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        shape: shape,
        side: BorderSide(color: scheme.outlineVariant),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      ),
    ),
    popupMenuTheme: PopupMenuThemeData(
      shape: shape,
      elevation: 4,
      color: paper,
      surfaceTintColor: Colors.transparent,
    ),
    listTileTheme: ListTileThemeData(
      iconColor: scheme.primary,
      titleTextStyle: TextStyle(
        fontFamily: 'Vazirmatn',
        fontWeight: FontWeight.w600,
        fontSize: 15,
        color: scheme.onSurface,
      ),
      subtitleTextStyle: TextStyle(
        fontFamily: 'Vazirmatn',
        fontSize: 13,
        height: 1.5,
        color: scheme.onSurfaceVariant,
      ),
    ),
    appBarTheme: const AppBarTheme(
      backgroundColor: Colors.transparent,
      scrolledUnderElevation: 0,
      centerTitle: false,
    ),
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      shape: shape,
    ),
  );
}
