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
  late Future<Uint8List?> _future;
  late final StreamSubscription<String> _changes;

  @override
  void initState() {
    super.initState();
    _future = LibraryService.artwork(widget.path);
    // La portada se editó: se vuelve a leer del archivo.
    _changes = LibraryService.artworkChanges.listen((path) {
      if (path == widget.path && mounted) setState(() => _future = LibraryService.artwork(path));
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
    if (old.path != widget.path) _future = LibraryService.artwork(widget.path);
  }

  @override
  Widget build(BuildContext context) {
    // Decodifica la imagen al tamaño en pantalla para ahorrar memoria.
    final cacheSize = (widget.size * MediaQuery.devicePixelRatioOf(context)).round();
    return ClipRRect(
      borderRadius: BorderRadius.circular(widget.radius),
      child: SizedBox.square(
        dimension: widget.size,
        child: FutureBuilder<Uint8List?>(
          future: _future,
          builder: (context, snap) {
            final bytes = snap.data;
            if (bytes == null) return _placeholder();
            return Image.memory(
              bytes,
              fit: BoxFit.cover,
              cacheWidth: cacheSize,
              gaplessPlayback: true,
              errorBuilder: (_, __, ___) => _placeholder(),
            );
          },
        ),
      ),
    );
  }

  Widget _placeholder() => ColoredBox(
        color: context.placeholder,
        child: Icon(Icons.music_note_rounded, size: widget.size * 0.5, color: context.textFaint),
      );
}
