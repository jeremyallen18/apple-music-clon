import 'package:flutter/material.dart';

import '../utils/theme_colors.dart';
import '../models/collections.dart';
import '../screens/album_screen.dart';
import 'artwork.dart';

/// Portada con título y artista. Al tocarla abre el álbum.
class AlbumCard extends StatelessWidget {
  const AlbumCard({super.key, required this.album, required this.size, this.subtitle});

  final Album album;
  final double size;

  /// Texto bajo el título; por defecto, el artista.
  final String? subtitle;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      borderRadius: BorderRadius.circular(8),
      onTap: () => Navigator.of(context).push(
        MaterialPageRoute<void>(builder: (_) => AlbumScreen(album: album)),
      ),
      child: SizedBox(
        width: size,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Artwork(path: album.coverPath, size: size, radius: 8),
            const SizedBox(height: 6),
            Text(album.title,
                maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w600)),
            Text(subtitle ?? album.artist,
                maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(color: context.textMuted, fontSize: 13)),
          ],
        ),
      ),
    );
  }
}
