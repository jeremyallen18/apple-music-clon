import 'dart:ui';

import 'package:flutter/material.dart';

import '../utils/theme_colors.dart';

/// Fondo translúcido y difuminado para las barras que flotan sobre el contenido
/// (mini reproductor, navegación, barra superior de las colecciones).
class FrostedBar extends StatelessWidget {
  const FrostedBar({
    super.key,
    required this.child,
    this.topLine = true,
    this.bottomLine = false,
    this.opacity = 1,
  });

  final Widget child;
  final bool topLine;
  final bool bottomLine;

  /// Cuánto se ve la barra (0 a 1): para que aparezca al desplazarse.
  final double opacity;

  @override
  Widget build(BuildContext context) {
    final line = BorderSide(color: context.separator.withValues(alpha: opacity), width: 0.5);
    final decorated = DecoratedBox(
      decoration: BoxDecoration(
        color: context.barTint.withValues(alpha: context.barTint.a * opacity),
        border: Border(
          top: topLine ? line : BorderSide.none,
          bottom: bottomLine ? line : BorderSide.none,
        ),
      ),
      child: child,
    );
    // Sin opacidad no se difumina (es costoso), pero el árbol no cambia: si el
    // ClipRect apareciera recién al desplazar, los botones de la barra se
    // volverían a crear y se perdería un toque en curso.
    final blur = opacity > 0;
    return ClipRect(
      clipBehavior: blur ? Clip.hardEdge : Clip.none,
      // Dentro de un BackdropGroup (cada pantalla pone el suyo), las barras de
      // la misma pantalla comparten una sola lectura del fondo: es lo que más
      // cuesta del desenfoque. Sin BackdropGroup funciona como uno normal.
      child: BackdropFilter.grouped(
        enabled: blur,
        filter: ImageFilter.blur(sigmaX: 28 * opacity, sigmaY: 28 * opacity),
        child: decorated,
      ),
    );
  }
}
