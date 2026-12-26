import 'dart:ui' show ImageFilter, TileMode;

import 'package:material_ui/material_ui.dart';

// Bleu nuit de la marque, transparent.
const _barrierColor = Color(0x801B3152);
const _blur = 8.0;

/// Fenêtre pop-up sur fond flouté. À utiliser à la place de `showDialog`.
Future<T?> showBlurDialog<T>({
  required BuildContext context,
  required WidgetBuilder builder,
  bool barrierDismissible = true,
}) {
  final navigator = Navigator.of(context, rootNavigator: true);
  return navigator.push<T>(
    _BlurDialogRoute<T>(
      context: context,
      builder: builder,
      barrierDismissible: barrierDismissible,
      themes: InheritedTheme.capture(from: context, to: navigator.context),
    ),
  );
}

/// Panneau qui monte du bas, sur fond flouté.
Future<T?> showBlurSheet<T>({
  required BuildContext context,
  required WidgetBuilder builder,
  Color? backgroundColor,
  ShapeBorder? shape,
}) {
  final navigator = Navigator.of(context);
  return navigator.push<T>(
    _BlurSheetRoute<T>(
      builder: builder,
      capturedThemes: InheritedTheme.capture(
        from: context,
        to: navigator.context,
      ),
      barrierLabel: MaterialLocalizations.of(context).scrimLabel,
      backgroundColor: backgroundColor,
      shape: shape,
    ),
  );
}

class _BlurDialogRoute<T> extends DialogRoute<T> {
  _BlurDialogRoute({
    required super.context,
    required super.builder,
    super.barrierDismissible,
    super.themes,
  }) : super(barrierColor: _barrierColor);

  @override
  Widget buildModalBarrier() =>
      _Blur(animation: animation!, child: super.buildModalBarrier());
}

class _BlurSheetRoute<T> extends ModalBottomSheetRoute<T> {
  _BlurSheetRoute({
    required super.builder,
    super.capturedThemes,
    super.barrierLabel,
    super.backgroundColor,
    super.shape,
  }) : super(isScrollControlled: true, modalBarrierColor: _barrierColor);

  @override
  Widget buildModalBarrier() =>
      _Blur(animation: animation!, child: super.buildModalBarrier());
}

/// Floute ce qui est derrière, progressivement avec l'ouverture.
class _Blur extends StatelessWidget {
  const _Blur({required this.animation, required this.child});

  final Animation<double> animation;
  final Widget child;

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: animation,
    child: child,
    builder: (context, child) {
      final sigma = _blur * animation.value;
      return BackdropFilter(
        enabled: sigma > 0.1,
        filter: ImageFilter.blur(
          sigmaX: sigma,
          sigmaY: sigma,
          tileMode: TileMode.mirror,
        ),
        child: child,
      );
    },
  );
}
