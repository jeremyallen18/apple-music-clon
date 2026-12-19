import 'dart:math';

import 'package:flutter/widgets.dart';

/// Ancho máximo de los ajustes y formularios: en pantallas anchas se centran
/// para que las filas no queden demasiado largas.
const kReadableWidth = 680.0;

/// Diseño según la forma de la pantalla.
extension ScreenLayout on BuildContext {
  /// La pantalla es más ancha que alta (teléfono girado o tableta apaisada).
  /// Entonces la navegación va a un costado y varias pantallas se reparten en dos columnas.
  bool get isLandscape {
    final size = MediaQuery.sizeOf(this);
    return size.width > size.height;
  }

  /// Ancho de la columna izquierda en las pantallas de dos columnas (letra, cola, colecciones).
  double get sidePaneWidth => (MediaQuery.sizeOf(this).width * 0.4).clamp(280.0, 420.0);
}

/// Margen a cada lado para que el contenido no pase de [maxWidth] en un espacio de ancho [width].
double centeredInset(double width, [double maxWidth = kReadableWidth]) => max(0.0, (width - maxWidth) / 2);

/// Márgenes laterales de los ajustes y formularios en un espacio de ancho
/// [width]: dejan libres los costados del sistema y, en pantallas anchas,
/// centran el contenido con un ancho máximo de [kReadableWidth].
/// Se usan como relleno de la lista: así se puede desplazar desde cualquier parte.
EdgeInsets readableSides(BuildContext context, double width) {
  final padding = MediaQuery.paddingOf(context);
  final extra = centeredInset(width - padding.left - padding.right);
  return EdgeInsets.only(left: padding.left + extra, right: padding.right + extra);
}

/// Deja libres los costados que tapan la cámara o la barra de navegación del
/// sistema (en horizontal quedan a la izquierda y a la derecha). Arriba y
/// abajo no cambia nada: de eso se encarga cada pantalla.
class SafeSides extends StatelessWidget {
  const SafeSides({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => SafeArea(top: false, bottom: false, child: child);
}
