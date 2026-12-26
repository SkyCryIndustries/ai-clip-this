import 'package:material_ui/material_ui.dart';

/// Palette SkyCry : ciel glacé, montagnes bleues et corail.
class AppColors {
  AppColors._();

  static const background = Color(0xFFE6F1FB);
  static const surface = Color(0xFFFBFDFF);
  static const surfaceLow = Color(0xFFEFF6FD);

  // Textes, du plus fort au plus discret (tous lisibles sur [surface]).
  static const ink = Color(0xFF1B3152);
  static const inkSoft = Color(0xFF3A557A);
  static const muted = Color(0xFF52708F);
  static const faint = Color(0xFF5B7899);

  // Bleus : contours, montagnes, informations.
  static const sky = Color(0xFF7CC0EE);
  static const blue = Color(0xFF5BA3D9);
  static const mountain = Color(0xFF8DB8DF);
  static const mountainNear = Color(0xFFB0D0EC);
  static const blueText = Color(0xFF2B6CA3);
  static const line = Color(0xFFB9D5EC);
  static const track = Color(0xFFDFEBF6);

  // Corail : actions et temps forts.
  static const coralLight = Color(0xFFFF9676);
  static const coral = Color(0xFFF0785A);
  static const coralDeep = Color(0xFFE5583A);
  static const coralText = Color(0xFFC9482B);
  static const peach = Color(0xFFFFE3D8);

  static const success = Color(0xFF1F8A5B);
  static const warning = Color(0xFFA8540A);
  static const error = Color(0xFFC02F2F);

  static const coralGradient = LinearGradient(
    begin: Alignment.topCenter,
    end: Alignment.bottomCenter,
    colors: [coralLight, coralDeep],
  );
}
