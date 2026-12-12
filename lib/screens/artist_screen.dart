import 'package:flutter/material.dart';

import '../utils/theme_colors.dart';
import '../models/collections.dart';
import '../services/library_index.dart';
import '../widgets/album_card.dart';
import '../widgets/artwork.dart';
import '../widgets/mini_player.dart';
import '../widgets/play_buttons.dart';
import '../widgets/song_actions.dart';
import '../widgets/song_tile.dart';

/// Álbumes y canciones de un artista.
class ArtistScreen extends StatelessWidget {
  const ArtistScreen({super.key, required this.artist});

  final Artist artist;

  // Se reconstruye si se editan los datos de alguna canción.
  @override
  Widget build(BuildContext context) =>
      ListenableBuilder(listenable: libraryIndex, builder: (context, _) => _build(context));

  Widget _build(BuildContext context) {
    final songs = freshSongs(artist.songs);
    return Scaffold(
      appBar: AppBar(
        actions: [
          IconButton(
            tooltip: 'Más opciones',
            icon: const Icon(Icons.more_vert_rounded),
            onPressed: () => showSongActions(context, songs, artist.name),
          ),
        ],
      ),
      body: Builder(
        builder: (context) => ListView.builder(
          itemCount: songs.length + 1,
          itemBuilder: (context, i) {
            if (i > 0) {
              return SongTile(queue: songs, index: i - 1, subtitle: songs[i - 1].album);
            }
            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Center(
                  child: ClipOval(child: Artwork(path: artist.coverPath, size: 160, radius: 0)),
                ),
                const SizedBox(height: 16),
                Center(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    child: Text(artist.name,
                        textAlign: TextAlign.center, style: const TextStyle(fontSize: 26, fontWeight: FontWeight.bold)),
                  ),
                ),
                Center(
                  child: Text(
                    '${_count(artist.albums.length, 'álbum', 'álbumes')} · '
                    '${_count(songs.length, 'canción', 'canciones')}',
                    style: TextStyle(color: context.textMuted),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.all(16),
                  child: PlayButtons(songs: songs),
                ),
                const _SectionTitle('Álbumes'),
                SizedBox(
                  height: 196,
                  child: ListView.separated(
                    scrollDirection: Axis.horizontal,
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    itemCount: artist.albums.length,
                    separatorBuilder: (_, __) => const SizedBox(width: 14),
                    itemBuilder: (context, j) {
                      final album = artist.albums[j];
                      return AlbumCard(
                        album: album,
                        size: 150,
                        subtitle: album.year?.toString() ?? _count(album.songs.length, 'canción', 'canciones'),
                      );
                    },
                  ),
                ),
                const _SectionTitle('Canciones'),
              ],
            );
          },
        ),
      ),
      bottomNavigationBar: const MiniPlayer(),
    );
  }

  static String _count(int n, String one, String many) => '$n ${n == 1 ? one : many}';
}

class _SectionTitle extends StatelessWidget {
  const _SectionTitle(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
        child: Text(text, style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
      );
}
