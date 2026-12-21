import 'package:flutter/material.dart';

import '../../models/thumbnails.dart';
import '../../utils/theme_colors.dart';

/// Miniatura de YouTube recortada al cuadrado (o al círculo, para canales).
/// Mientras carga, o si falla, muestra un ícono sobre gris.
class NetArtwork extends StatelessWidget {
  const NetArtwork({
    super.key,
    required this.thumbnails,
    required this.size,
    this.radius = 8,
    this.circle = false,
    this.icon = Icons.music_note_rounded,
  });

  final Thumbnails thumbnails;
  final double size;
  final double radius;
  final bool circle;

  /// Ícono cuando no hay imagen.
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    final ratio = MediaQuery.devicePixelRatioOf(context);
    final url = thumbnails.best(size, pixelRatio: ratio);
    final placeholder = ColoredBox(
      color: context.placeholder,
      child: Center(child: Icon(icon, size: size * 0.42, color: context.textFaint)),
    );
    final image = url == null
        ? placeholder
        : Image.network(
            url,
            fit: BoxFit.cover,
            // Se decodifica al tamaño en pantalla, no al de la imagen original.
            cacheWidth: (size * ratio * (16 / 9)).round(),
            gaplessPlayback: true,
            frameBuilder: (context, child, frame, sync) => frame == null && !sync ? placeholder : child,
            errorBuilder: (_, __, ___) => placeholder,
          );
    final clipped =
        circle ? ClipOval(child: image) : ClipRRect(borderRadius: BorderRadius.circular(radius), child: image);
    return SizedBox.square(dimension: size, child: ExcludeSemantics(child: clipped));
  }
}
