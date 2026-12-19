import 'package:flutter/material.dart';

import '../models/collections.dart';
import '../services/library_index.dart';
import '../utils/format.dart';
import '../widgets/album_card.dart';
import '../widgets/artwork.dart';
import '../widgets/collection_view.dart';
import '../widgets/media_card.dart';
import '../widgets/play_buttons.dart';
import '../widgets/song_actions.dart';
import '../widgets/song_tile.dart';

/// Álbumes y canciones de un artista.
class ArtistScreen extends StatelessWidget {
  const ArtistScreen({super.key, required this.artist});

  final Artist artist;

  static Route<void> route(Artist artist) => MaterialPageRoute<void>(builder: (_) => ArtistScreen(artist: artist));

  /// El artista llamado [name] en la biblioteca; null si no tiene canciones.
  static Artist? artistNamed(String name) {
    final key = name.toLowerCase();
    final songs = [
      for (final s in libraryIndex.value.values)
        if (s.artist.toLowerCase() == key) s,
    ];
    return songs.isEmpty ? null : groupArtists(songs).firstOrNull;
  }

  // Se reconstruye si se editan los datos de alguna canción.
  @override
  Widget build(BuildContext context) =>
      ListenableBuilder(listenable: libraryIndex, builder: (context, _) => _build(context));

  Widget _build(BuildContext context) {
    // Con los datos más recientes (por si se editó alguna canción).
    final current = artistNamed(artist.name) ?? artist;
    final songs = freshSongs(current.songs);
    final albums = current.albums;
    final cover = collectionCoverSize(context, widthFactor: 1, max: 180);
    const card = 150.0;

    return CollectionScaffold(
      title: current.name,
      revealOffset: collectionRevealOffset(context, cover),
      actions: [
        IconButton(
          tooltip: 'Más opciones',
          icon: const Icon(Icons.more_horiz_rounded),
          onPressed: () => showSongActions(context, songs, current.name),
        ),
      ],
      slivers: [
        SliverToBoxAdapter(
          child: CollectionHeader(
            cover: CoverShadow(
              circle: true,
              child: Artwork(path: current.coverPath, size: cover, radius: cover / 2),
            ),
            title: current.name,
            details: '${countLabel(albums.length, 'álbum', 'álbumes')} · ${countLabel(songs.length)}',
            buttons: PlayButtons(songs: songs),
          ),
        ),
        if (albums.isNotEmpty)
          SliverToBoxAdapter(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const SectionHeader(title: 'Álbumes'),
                Shelf(
                  height: MediaCard.heightFor(context, card),
                  itemCount: albums.length,
                  itemBuilder: (context, i) {
                    final album = albums[i];
                    return AlbumCard(
                      album: album,
                      size: card,
                      subtitle: album.year?.toString() ?? countLabel(album.songs.length),
                    );
                  },
                ),
              ],
            ),
          ),
        const SliverToBoxAdapter(
          child: SectionHeader(title: 'Canciones', padding: EdgeInsets.fromLTRB(20, 28, 20, 4)),
        ),
        SliverList.builder(
          itemCount: songs.length,
          itemBuilder: (context, i) => SongTile(
            queue: songs,
            index: i,
            subtitle: songs[i].album,
            separator: i < songs.length - 1,
            linkArtist: false,
          ),
        ),
      ],
    );
  }
}
