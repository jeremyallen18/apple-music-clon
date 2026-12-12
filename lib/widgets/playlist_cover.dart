import 'package:flutter/material.dart';

import '../utils/theme_colors.dart';
import '../models/playlist.dart';
import '../services/library_index.dart';
import 'artwork.dart';

/// Portada de una lista: un corazón para Favoritos; si no, la de su primera
/// canción disponible, o un ícono.
class PlaylistCover extends StatelessWidget {
  const PlaylistCover({super.key, required this.playlist, this.size = 52, this.radius = 6});

  final Playlist playlist;
  final double size;
  final double radius;

  @override
  Widget build(BuildContext context) {
    if (playlist.isFavorites) {
      return Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(radius),
          gradient: const LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [Color(0xfffc3c44), Color(0xff8a1f3d)],
          ),
        ),
        child: Icon(Icons.favorite_rounded, size: size * 0.5, color: Colors.white),
      );
    }
    final library = libraryIndex.value;
    final first = playlist.paths.where(library.containsKey).firstOrNull;
    if (first != null) return Artwork(path: first, size: size, radius: radius);
    return ClipRRect(
      borderRadius: BorderRadius.circular(radius),
      child: SizedBox.square(
        dimension: size,
        child: ColoredBox(
          color: context.placeholder,
          child: Icon(Icons.queue_music_rounded, size: size * 0.5, color: context.textFaint),
        ),
      ),
    );
  }
}
