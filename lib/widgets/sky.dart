import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../theme/app_colors.dart';
import '../theme/sky_theme.dart';

/// Carte blanche aux coins coupés, contour bleu.
class SkyCard extends StatelessWidget {
  const SkyCard({
    super.key,
    required this.child,
    this.padding = EdgeInsets.zero,
    this.onTap,
    this.cut = 12,
  });

  final Widget child;
  final EdgeInsets padding;
  final VoidCallback? onTap;
  final double cut;

  @override
  Widget build(BuildContext context) => Material(
    color: AppColors.surface,
    shape: skyShape(cut: cut),
    clipBehavior: Clip.antiAlias,
    child: Ink(
      width: double.infinity,
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Colors.white, Color(0xFFF1F7FE)],
        ),
      ),
      child: InkWell(
        onTap: onTap,
        child: Padding(padding: padding, child: child),
      ),
    ),
  );
}

/// Petite pastille aux coins coupés, pour une icône ou un numéro.
class SkyBadge extends StatelessWidget {
  const SkyBadge({super.key, required this.child, this.size = 46});

  final Widget child;
  final double size;

  @override
  Widget build(BuildContext context) => Container(
    width: size,
    height: size,
    alignment: Alignment.center,
    decoration: ShapeDecoration(
      color: AppColors.peach,
      shape: skyShape(cut: size * 0.24, width: 0),
    ),
    child: child,
  );
}

/// Choix entre plusieurs options : la sélection est en corail.
class SkySegmented<T> extends StatelessWidget {
  const SkySegmented({
    super.key,
    required this.values,
    required this.selected,
    required this.label,
    required this.onChanged,
    this.icon,
  });

  final List<T> values;
  final T selected;
  final String Function(T) label;
  final IconData Function(T)? icon;

  /// `null` : choix bloqué (analyse en cours).
  final ValueChanged<T>? onChanged;

  @override
  Widget build(BuildContext context) => Opacity(
    opacity: onChanged == null ? 0.55 : 1,
    child: Container(
      height: 48,
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: AppColors.line, width: 1.5),
      ),
      child: Row(
        children: [for (final v in values) Expanded(child: _option(v))],
      ),
    ),
  );

  Widget _option(T value) {
    final on = value == selected;
    final color = on ? Colors.white : AppColors.muted;
    return Semantics(
      button: true,
      selected: on,
      child: Material(
        type: MaterialType.transparency,
        child: Ink(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(4),
            gradient: on ? AppColors.coralGradient : null,
          ),
          child: InkWell(
            borderRadius: BorderRadius.circular(4),
            onTap: onChanged == null || on ? null : () => onChanged!(value),
            child: Center(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 6),
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Row(
                    children: [
                      if (icon != null) ...[
                        Icon(icon!(value), size: 18, color: color),
                        const SizedBox(width: 6),
                      ],
                      Text(
                        label(value),
                        style: TextStyle(
                          color: color,
                          fontSize: 15,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Barre de progression du bleu au corail. [value] `null` : durée inconnue.
class SkyProgress extends StatelessWidget {
  const SkyProgress({super.key, required this.value});

  final double? value;

  @override
  Widget build(BuildContext context) {
    final v = value;
    return ClipRRect(
      borderRadius: BorderRadius.circular(5),
      child: v == null
          ? const LinearProgressIndicator(minHeight: 10)
          : Semantics(
              value: '${(v * 100).round()} %',
              child: SizedBox(
                height: 10,
                width: double.infinity,
                child: ColoredBox(
                  color: AppColors.track,
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: FractionallySizedBox(
                      widthFactor: v.clamp(0.0, 1.0),
                      child: const DecoratedBox(
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            colors: [AppColors.sky, AppColors.coral],
                          ),
                        ),
                        child: SizedBox.expand(),
                      ),
                    ),
                  ),
                ),
              ),
            ),
    );
  }
}

/// Marge de côté : sur un grand écran, le contenu reste au centre au lieu
/// de s'étirer.
double skyGutter(BuildContext context, {double maxWidth = 820}) =>
    math.max(22, (MediaQuery.sizeOf(context).width - maxWidth) / 2);

/// En-tête des écrans : ciel, montagnes et ligne de lumière.
class SkyHeader extends StatelessWidget {
  const SkyHeader({super.key, required this.child, this.height = 118});

  final Widget child;
  final double height;

  @override
  Widget build(BuildContext context) {
    final top = MediaQuery.paddingOf(context).top;
    return SizedBox(
      height: height + top,
      width: double.infinity,
      child: CustomPaint(
        painter: const _SkyPainter(),
        child: Padding(
          padding: EdgeInsets.fromLTRB(
            skyGutter(context),
            top + 16,
            skyGutter(context),
            14,
          ),
          child: Align(alignment: Alignment.topLeft, child: child),
        ),
      ),
    );
  }
}

class _SkyPainter extends CustomPainter {
  const _SkyPainter();

  static const _tile = 420.0;
  // Crêtes sur une largeur de [_tile], hauteurs en part de l'en-tête.
  static const _far = [
    (0.0, .68), (.10, .57), (.18, .66), (.28, .47), (.38, .64), //
    (.47, .54), (.56, .68), (.66, .49), (.76, .63), (.87, .52), (1.0, .68),
  ];
  static const _near = [
    (0.0, .82), (.13, .70), (.24, .80), (.38, .66), (.52, .80), //
    (.65, .66), (.78, .82), (.90, .71), (1.0, .82),
  ];
  static const _snow = [
    (0.0, .97), (.15, .88), (.33, .98), (.5, .87), (.68, .98), (.86, .89), //
    (1.0, .97),
  ];

  Path _ridge(Size size, List<(double, double)> points) {
    final path = Path()..moveTo(0, size.height);
    for (var x = 0.0; x < size.width + _tile; x += _tile) {
      for (final (dx, y) in points) {
        path.lineTo(x + dx * _tile, y * size.height);
      }
    }
    return path
      ..lineTo(size.width + _tile, size.height)
      ..close();
  }

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    canvas.clipRect(rect);
    canvas.drawRect(
      rect,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFFABD6F5), Color(0xFFD3E6F6), Color(0xFFE3ECF6)],
        ).createShader(rect),
    );
    // Quelques flocons, toujours au même endroit.
    final flake = Paint()..color = Colors.white;
    final random = math.Random(7);
    for (var i = 0; i < size.width / 36; i++) {
      canvas.drawCircle(
        Offset(
          random.nextDouble() * size.width,
          random.nextDouble() * size.height * .5,
        ),
        .8 + random.nextDouble() * .8,
        flake,
      );
    }
    canvas.drawPath(_ridge(size, _far), Paint()..color = AppColors.mountain);
    // Neige sur les deux plus hauts sommets.
    for (var x = 0.0; x < size.width; x += _tile) {
      for (final (dx, y) in const [(.28, .47), (.66, .49)]) {
        final peak = Offset(x + dx * _tile, y * size.height);
        canvas.drawPath(
          Path()
            ..moveTo(peak.dx, peak.dy)
            ..lineTo(peak.dx - 8, peak.dy + size.height * .10)
            ..lineTo(peak.dx - 1, peak.dy + size.height * .075)
            ..lineTo(peak.dx + 4, peak.dy + size.height * .125)
            ..lineTo(peak.dx + 11, peak.dy + size.height * .08)
            ..close(),
          Paint()..color = const Color(0xFFDDEDFA),
        );
      }
    }
    canvas.drawPath(
      _ridge(size, _near),
      Paint()..color = AppColors.mountainNear,
    );
    canvas.drawPath(_ridge(size, _snow), Paint()..color = AppColors.background);
    // Ligne de lumière.
    final line = Rect.fromLTWH(0, size.height - 3, size.width, 3);
    canvas.drawRect(
      line,
      Paint()
        ..shader = const LinearGradient(
          colors: [
            Color(0x005BA3D9),
            AppColors.blue,
            AppColors.sky,
            AppColors.coral,
            AppColors.sky,
            AppColors.blue,
            Color(0x005BA3D9),
          ],
          stops: [0, .15, .4, .5, .6, .85, 1],
        ).createShader(line),
    );
  }

  @override
  bool shouldRepaint(_SkyPainter oldDelegate) => false;
}

/// Titre d'écran, dans le style de la marque.
class SkyTitle extends StatelessWidget {
  const SkyTitle(this.text, {super.key, this.size = 28});

  final String text;
  final double size;

  @override
  Widget build(BuildContext context) => Text(
    text,
    style: TextStyle(
      fontSize: size,
      height: 1.1,
      fontWeight: FontWeight.w800,
      fontStyle: FontStyle.italic,
      color: AppColors.ink,
      shadows: const [Shadow(color: Colors.white, offset: Offset(0, 2))],
    ),
  );
}
