import 'package:flutter/material.dart';

import '../utils/theme_colors.dart';
import '../models/collections.dart';
import '../services/library_index.dart';
import '../widgets/artwork.dart';
import '../widgets/mini_player.dart';
import '../widgets/play_buttons.dart';
import '../widgets/song_actions.dart';
import '../widgets/song_tile.dart';

/// Pistas de un álbum en orden de disco y número de pista.
class AlbumScreen extends StatelessWidget {
  const AlbumScreen({super.key, required this.album});

  final Album album;

  // Se reconstruye si se editan los datos de alguna canción.
  @override
  Widget build(BuildContext context) =>
      ListenableBuilder(listenable: libraryIndex, builder: (context, _) => _build(context));

  Widget _build(BuildContext context) {
    final songs = freshSongs(album.songs);
    final minutes = album.totalDuration.inMinutes;
    final details = [
      if (album.year != null) '${album.year}',
      '${songs.length} ${songs.length == 1 ? 'canción' : 'canciones'}',
      if (minutes > 0) '$minutes min',
    ].join(' · ');
    // En recopilatorios se muestra el artista de cada pista.
    final mixedArtists = songs.map((s) => s.artist).toSet().length > 1;

    return Scaffold(
      appBar: AppBar(
        actions: [
          IconButton(
            tooltip: 'Más opciones',
            icon: const Icon(Icons.more_vert_rounded),
            onPressed: () => showSongActions(context, songs, album.title),
          ),
        ],
      ),
      body: Builder(
        builder: (context) => ListView.builder(
          itemCount: songs.length + 1,
          itemBuilder: (context, i) {
            if (i == 0) {
              return Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
                child: Column(
                  children: [
                    LayoutBuilder(
                      builder: (context, c) => Artwork(
                        path: album.coverPath,
                        size: (c.maxWidth * 0.65).clamp(120.0, 300.0),
                        radius: 12,
                      ),
                    ),
                    const SizedBox(height: 16),
                    Text(album.title,
                        textAlign: TextAlign.center, style: const TextStyle(fontSize: 22, fontWeight: FontWeight.bold)),
                    const SizedBox(height: 4),
                    Text(album.artist,
                        textAlign: TextAlign.center,
                        style: TextStyle(fontSize: 17, color: Theme.of(context).colorScheme.primary)),
                    const SizedBox(height: 4),
                    Text(details, style: TextStyle(color: context.textMuted)),
                    const SizedBox(height: 16),
                    PlayButtons(songs: songs),
                  ],
                ),
              );
            }
            final song = songs[i - 1];
            return SongTile(
              queue: songs,
              index: i - 1,
              showArtwork: false,
              subtitle: mixedArtists
                  ? song.artist
                  : (song.discNumber != null && song.discNumber! > 1 ? 'Disco ${song.discNumber}' : album.artist),
            );
          },
        ),
      ),
      bottomNavigationBar: const MiniPlayer(),
    );
  }
}
