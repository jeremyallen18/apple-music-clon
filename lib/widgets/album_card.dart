import 'package:flutter/material.dart';

import '../models/collections.dart';
import '../screens/album_screen.dart';
import '../services/library_index.dart';
import 'artwork.dart';
import 'media_card.dart';
import 'song_actions.dart';

/// Portada con título y artista. Al tocarla abre el álbum; al mantenerla
/// presionada muestra sus acciones (cola, listas).
class AlbumCard extends StatelessWidget {
  const AlbumCard({super.key, required this.album, required this.size, this.subtitle});

  final Album album;
  final double size;

  /// Texto bajo el título; por defecto, el artista.
  final String? subtitle;

  @override
  Widget build(BuildContext context) {
    return MediaCard(
      width: size,
      cover: Artwork(path: album.coverPath, size: size, radius: 10),
      title: album.title,
      subtitle: subtitle ?? album.artist,
      onTap: () => Navigator.of(context).push(AlbumScreen.route(album)),
      onLongPress: () => showSongActions(context, freshSongs(album.songs), album.title),
    );
  }
}
