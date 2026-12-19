import 'package:flutter/material.dart';

import '../models/collections.dart';
import '../models/song.dart';
import '../services/library_index.dart';
import '../utils/app_theme.dart';
import '../utils/format.dart';
import '../utils/theme_colors.dart';
import '../widgets/artwork.dart';
import '../widgets/collection_view.dart';
import '../widgets/play_buttons.dart';
import '../widgets/song_actions.dart';
import '../widgets/song_tile.dart';
import 'artist_screen.dart';

/// Pistas de un álbum en orden de disco y número de pista.
class AlbumScreen extends StatelessWidget {
  const AlbumScreen({super.key, required this.album});

  final Album album;

  static Route<void> route(Album album) => MaterialPageRoute<void>(builder: (_) => AlbumScreen(album: album));

  /// El álbum de [song] en la biblioteca; null si la canción no tiene álbum.
  static Album? albumOf(Song song) {
    if (song.album == kUnknownAlbum) return null;
    final title = song.album.toLowerCase();
    final owner = (song.albumArtist ?? '').toLowerCase();
    final songs = [
      for (final s in libraryIndex.value.values)
        if (s.album.toLowerCase() == title && (s.albumArtist ?? '').toLowerCase() == owner) s,
    ];
    return songs.isEmpty ? null : groupAlbums(songs).firstOrNull;
  }

  // Se reconstruye si se editan los datos de alguna canción.
  @override
  Widget build(BuildContext context) =>
      ListenableBuilder(listenable: libraryIndex, builder: (context, _) => _build(context));

  Widget _build(BuildContext context) {
    final songs = freshSongs(album.songs);
    // En recopilatorios se muestra el artista de cada pista.
    final mixedArtists = songs.map((s) => s.artist).toSet().length > 1;
    final multiDisc = songs.map((s) => s.discNumber ?? 1).toSet().length > 1;
    final genre = _mainGenre(songs);
    final artist = ArtistScreen.artistNamed(album.artist);
    final details = [if (genre != null) genre.toUpperCase(), if (album.year != null) '${album.year}'].join(' · ');
    final cover = collectionCoverSize(context, widthFactor: 0.62, max: 300);
    final total = songs.fold(Duration.zero, (sum, s) => sum + (s.duration ?? Duration.zero));

    // Filas: encabezado de disco (si hay varios) y canciones.
    final rows = <int>[]; // >= 0: índice de canción; < 0: encabezado del disco -n.
    int? lastDisc;
    for (var i = 0; i < songs.length; i++) {
      final disc = songs[i].discNumber ?? 1;
      if (multiDisc && disc != lastDisc) rows.add(-disc);
      lastDisc = disc;
      rows.add(i);
    }

    return CollectionScaffold(
      title: album.title,
      revealOffset: collectionRevealOffset(context, cover),
      actions: [
        IconButton(
          tooltip: 'Más opciones',
          icon: const Icon(Icons.more_horiz_rounded),
          onPressed: () => showSongActions(context, songs, album.title),
        ),
      ],
      slivers: [
        SliverToBoxAdapter(
          child: CollectionHeader(
            cover: CoverShadow(child: Artwork(path: album.coverPath, size: cover, radius: 12)),
            title: album.title,
            subtitle: album.artist,
            onSubtitleTap: artist == null ? null : () => Navigator.of(context).push(ArtistScreen.route(artist)),
            details: details,
            buttons: PlayButtons(songs: songs),
          ),
        ),
        const SliverToBoxAdapter(child: SizedBox(height: 8)),
        SliverList.builder(
          itemCount: rows.length,
          itemBuilder: (context, r) {
            final row = rows[r];
            if (row < 0) {
              return Padding(
                padding: const EdgeInsets.fromLTRB(20, 18, 20, 4),
                child: Text(
                  'DISCO ${-row}',
                  style: AppText.eyebrow.copyWith(color: context.textMuted),
                ),
              );
            }
            final song = songs[row];
            final nextIsSong = r + 1 < rows.length && rows[r + 1] >= 0;
            return SongTile(
              queue: songs,
              index: row,
              showArtwork: false,
              subtitle: mixedArtists ? song.artist : '',
              separator: nextIsSong,
              linkAlbum: false,
              linkArtist: mixedArtists,
            );
          },
        ),
        SliverToBoxAdapter(child: CollectionFooter('${countLabel(songs.length)}, ${totalDurationLabel(total)}')),
      ],
    );
  }

  /// El género que más se repite entre las pistas.
  static String? _mainGenre(List<Song> songs) {
    final counts = <String, int>{};
    for (final s in songs) {
      for (final g in s.genres) {
        counts[g] = (counts[g] ?? 0) + 1;
      }
    }
    if (counts.isEmpty) return null;
    return counts.entries.reduce((a, b) => b.value > a.value ? b : a).key;
  }
}
