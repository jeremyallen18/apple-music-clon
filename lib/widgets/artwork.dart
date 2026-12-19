import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/material.dart';

import '../utils/theme_colors.dart';
import '../services/library_service.dart';

/// Portada incrustada de una pista, con un ícono si no tiene.
class Artwork extends StatefulWidget {
  const Artwork({super.key, required this.path, this.size = 48, this.radius = 6});

  final String path;
  final double size;
  final double radius;

  @override
  State<Artwork> createState() => _ArtworkState();
}

class _ArtworkState extends State<Artwork> {
  Uint8List? _bytes;
  late final StreamSubscription<String> _changes;

  /// Cuenta las lecturas pedidas: si llega una respuesta vieja (la ruta cambió
  /// mientras se leía), se descarta.
  int _request = 0;

  @override
  void initState() {
    super.initState();
    _load(widget.path);
    // La portada se editó: se vuelve a leer del archivo.
    _changes = LibraryService.artworkChanges.listen((path) {
      if (path == widget.path && mounted) setState(() => _load(path));
    });
  }

  @override
  void dispose() {
    _changes.cancel();
    super.dispose();
  }

  @override
  void didUpdateWidget(Artwork old) {
    super.didUpdateWidget(old);
    if (old.path != widget.path) _load(widget.path);
  }

  /// Si la portada ya está en la caché se usa al instante: sin el ícono de
  /// relleno por un cuadro al abrir una pantalla o volver a una lista.
  void _load(String path) {
    final request = ++_request;
    final cached = LibraryService.cachedArtwork(path);
    if (cached.found) {
      _bytes = cached.bytes;
      return;
    }
    _bytes = null;
    LibraryService.artwork(path).then((bytes) {
      if (mounted && request == _request && bytes != null) setState(() => _bytes = bytes);
    });
  }

  @override
  Widget build(BuildContext context) {
    // Decodifica la imagen al tamaño en pantalla para ahorrar memoria.
    final cacheSize = (widget.size * MediaQuery.devicePixelRatioOf(context)).round();
    final bytes = _bytes;
    return ClipRRect(
      borderRadius: BorderRadius.circular(widget.radius),
      child: SizedBox.square(
        dimension: widget.size,
        child: bytes == null
            ? _placeholder()
            : Image.memory(
                bytes,
                fit: BoxFit.cover,
                cacheWidth: cacheSize,
                gaplessPlayback: true,
                errorBuilder: (_, __, ___) => _placeholder(),
              ),
      ),
    );
  }

  Widget _placeholder() => ColoredBox(
        color: context.placeholder,
        child: Icon(Icons.music_note_rounded, size: widget.size * 0.5, color: context.textFaint),
      );
}
