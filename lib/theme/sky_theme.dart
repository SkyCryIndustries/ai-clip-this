import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'app_colors.dart';

/// Forme signature : coins coupés, contour bleu.
BeveledRectangleBorder skyShape({
  double cut = 12,
  Color color = AppColors.blue,
  double width = 1.5,
}) => BeveledRectangleBorder(
  borderRadius: BorderRadius.circular(cut),
  side: width == 0 ? BorderSide.none : BorderSide(color: color, width: width),
);

/// Icônes sombres dans la barre d'état du téléphone : l'app est claire.
const skyOverlay = SystemUiOverlayStyle(
  statusBarColor: Colors.transparent,
  statusBarIconBrightness: Brightness.dark,
  statusBarBrightness: Brightness.light,
  systemNavigationBarColor: AppColors.surface,
  systemNavigationBarIconBrightness: Brightness.dark,
);

/// Fond corail en dégradé pour un bouton aux coins coupés.
ButtonLayerBuilder coralFill(double cut) =>
    (context, states, child) => DecoratedBox(
      decoration: ShapeDecoration(
        shape: skyShape(cut: cut, width: 0),
        color: states.contains(WidgetState.disabled) ? AppColors.track : null,
        gradient: states.contains(WidgetState.disabled)
            ? null
            : AppColors.coralGradient,
      ),
      child: child,
    );

/// Bouton icône corail aux coins coupés.
ButtonStyle coralIconStyle({required double size, required double cut}) =>
    IconButton.styleFrom(
      backgroundColor: AppColors.coralDeep,
      foregroundColor: Colors.white,
      fixedSize: Size.square(size),
      shape: skyShape(cut: cut, width: 0),
    ).copyWith(backgroundBuilder: coralFill(cut));

ThemeData skyTheme() {
  const scheme = ColorScheme.light(
    primary: AppColors.coralText,
    onPrimary: Colors.white,
    secondary: AppColors.blue,
    surface: AppColors.surface,
    onSurface: AppColors.ink,
    onSurfaceVariant: AppColors.muted,
    outline: AppColors.blue,
    outlineVariant: AppColors.line,
    error: AppColors.error,
  );
  final base = ThemeData(
    colorScheme: scheme,
    fontFamily: 'Exo2',
    scaffoldBackgroundColor: AppColors.background,
  );
  const label = TextStyle(
    fontFamily: 'Exo2',
    fontSize: 15,
    fontWeight: FontWeight.w700,
  );

  // Boutons d'action : dégradé corail, coins coupés.
  final action = ButtonStyle(
    foregroundColor: WidgetStateProperty.resolveWith(
      (s) => s.contains(WidgetState.disabled) ? AppColors.muted : Colors.white,
    ),
    backgroundColor: WidgetStateProperty.resolveWith(
      (s) => s.contains(WidgetState.disabled)
          ? AppColors.track
          : AppColors.coralDeep,
    ),
    backgroundBuilder: coralFill(9),
    elevation: const WidgetStatePropertyAll(0),
    shape: WidgetStatePropertyAll(skyShape(cut: 9, width: 0)),
    textStyle: const WidgetStatePropertyAll(label),
  );

  return base.copyWith(
    textTheme: base.textTheme.apply(
      bodyColor: AppColors.ink,
      displayColor: AppColors.ink,
    ),
    elevatedButtonTheme: ElevatedButtonThemeData(style: action),
    filledButtonTheme: FilledButtonThemeData(style: action),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: ButtonStyle(
        foregroundColor: WidgetStateProperty.resolveWith(
          (s) => s.contains(WidgetState.disabled)
              ? AppColors.muted
              : AppColors.coralText,
        ),
        backgroundColor: const WidgetStatePropertyAll(AppColors.surface),
        side: WidgetStateProperty.resolveWith(
          (s) => BorderSide(
            color: s.contains(WidgetState.disabled)
                ? AppColors.line
                : AppColors.coral,
            width: 2,
          ),
        ),
        shape: WidgetStatePropertyAll(skyShape(cut: 9)),
        textStyle: const WidgetStatePropertyAll(label),
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(
        foregroundColor: AppColors.blueText,
        shape: skyShape(cut: 7, width: 0),
        textStyle: label.copyWith(fontSize: 14),
      ),
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: AppColors.surface,
      surfaceTintColor: Colors.transparent,
      shape: skyShape(cut: 20, width: 2),
      titleTextStyle: const TextStyle(
        fontFamily: 'Exo2',
        fontSize: 21,
        fontWeight: FontWeight.w800,
        color: AppColors.ink,
      ),
      contentTextStyle: const TextStyle(
        fontFamily: 'Exo2',
        fontSize: 15,
        fontWeight: FontWeight.w500,
        color: AppColors.inkSoft,
      ),
    ),
    appBarTheme: const AppBarTheme(
      backgroundColor: AppColors.surface,
      foregroundColor: AppColors.ink,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      systemOverlayStyle: skyOverlay,
    ),
    inputDecorationTheme: const InputDecorationThemeData(
      labelStyle: TextStyle(color: AppColors.muted),
      hintStyle: TextStyle(color: AppColors.faint),
      enabledBorder: OutlineInputBorder(
        borderSide: BorderSide(color: AppColors.blue, width: 1.5),
      ),
      focusedBorder: OutlineInputBorder(
        borderSide: BorderSide(color: AppColors.coral, width: 2),
      ),
    ),
    snackBarTheme: SnackBarThemeData(
      backgroundColor: AppColors.ink,
      contentTextStyle: label.copyWith(
        color: Colors.white,
        fontSize: 14,
        fontWeight: FontWeight.w600,
      ),
      behavior: SnackBarBehavior.floating,
      shape: skyShape(cut: 9, width: 0),
    ),
    switchTheme: SwitchThemeData(
      thumbColor: WidgetStateProperty.resolveWith(
        (s) =>
            s.contains(WidgetState.selected) ? Colors.white : AppColors.faint,
      ),
      trackColor: WidgetStateProperty.resolveWith(
        (s) => s.contains(WidgetState.selected)
            ? AppColors.coral
            : AppColors.track,
      ),
      trackOutlineColor: WidgetStateProperty.resolveWith(
        (s) =>
            s.contains(WidgetState.selected) ? AppColors.coral : AppColors.line,
      ),
    ),
    checkboxTheme: CheckboxThemeData(
      side: const BorderSide(color: AppColors.blue, width: 2),
      shape: skyShape(cut: 4),
      fillColor: WidgetStateProperty.resolveWith(
        (s) => s.contains(WidgetState.selected)
            ? AppColors.coralDeep
            : Colors.transparent,
      ),
      checkColor: const WidgetStatePropertyAll(Colors.white),
    ),
    sliderTheme: const SliderThemeData(
      activeTrackColor: AppColors.coral,
      inactiveTrackColor: AppColors.track,
      thumbColor: AppColors.coralDeep,
    ),
    progressIndicatorTheme: const ProgressIndicatorThemeData(
      color: AppColors.coral,
      linearTrackColor: AppColors.track,
    ),
  );
}
