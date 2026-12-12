import 'package:audio_service/audio_service.dart';

import '../models/collections.dart';
import '../models/song.dart';
import '../utils/format.dart';
import 'play_stats.dart';
import 'playlist_store.dart';

/// Biblioteca navegable para Android Auto (y otros clientes de MediaBrowser).
///
/// Las carpetas tienen ids como `artist:Nombre` o `playlist:123`. Cada canción
/// lleva el id de su carpeta y su ruta, separados por [_sep], para que al
/// elegirla suene la carpeta entera empezando por ella.
class MediaBrowser {
  MediaBrowser(List<Song> library, {PlaylistStore? store, PlayStats? stats})
      : _library = sortSongs(library, SongSort.title),
        _store = store ?? playlists,
        _stats = stats ?? playStats;

  final List<Song> _library;
  final PlaylistStore _store;
  final PlayStats _stats;

  static const songsId = 'songs';
  static const artistsId = 'artists';
  static const albumsId = 'albums';
  static const playlistsId = 'playlists';
  static const recentlyAddedId = 'recently_added';
  static const mostPlayedId = 'most_played';

  static const _sep = '\u001e';
  static const _albumSep = '\u001f';

  /// Máximo de resultados de búsqueda que se muestran en el auto.
  static const searchLimit = 50;

  static String searchId(String query) => 'search:$query';
  static String artistId(String name) => 'artist:$name';
  static String albumId(Album a) => 'album:${a.title}$_albumSep${a.artist}';
  static String playlistId(String id) => 'playlist:$id';
  static String songId(String parent, Song s) => '$parent$_sep${s.path}';

  List<MediaItem> children(String parentId) {
    switch (parentId) {
      case AudioService.browsableRootId:
        return [
          _folder(songsId, 'Canciones', '${_library.length} canciones'),
          _folder(artistsId, 'Artistas'),
          _folder(albumsId, 'Álbumes'),
          _folder(playlistsId, 'Listas'),
        ];
      case AudioService.recentRootId:
        return const [];
      case artistsId:
        return [
          for (final a in groupArtists(_library)) _folder(artistId(a.name), a.name, _count(a.songs.length)),
        ];
      case albumsId:
        return [
          for (final a in groupAlbums(_library)) _folder(albumId(a), a.title, a.artist),
        ];
      case playlistsId:
        final all = _store.all;
        return [
          for (final p in all.where((p) => p.isFavorites)) _folder(playlistId(p.id), p.name),
          _folder(recentlyAddedId, 'Agregadas recientemente'),
          _folder(mostPlayedId, 'Más escuchadas'),
          for (final p in all.where((p) => !p.isFavorites)) _folder(playlistId(p.id), p.name),
        ];
    }
    return [for (final s in songsFor(parentId)) _song(parentId, s)];
  }

  /// Canciones de una carpeta, en el orden en que deben sonar.
  List<Song> songsFor(String parentId) {
    if (parentId == songsId) return _library;
    if (parentId == recentlyAddedId) return sortSongs(_library, SongSort.added).take(50).toList();
    if (parentId == mostPlayedId) return _stats.mostPlayed(_library);

    final colon = parentId.indexOf(':');
    if (colon < 0) return const [];
    final value = parentId.substring(colon + 1);
    switch (parentId.substring(0, colon)) {
      case 'artist':
        final artist = groupArtists(_library).where((a) => a.name == value).firstOrNull;
        return artist == null ? const [] : sortSongs(artist.songs, SongSort.album);
      case 'album':
        final [title, artist] = value.split(_albumSep).followedBy(['']).take(2).toList();
        return groupAlbums(_library).where((a) => a.title == title && a.artist == artist).firstOrNull?.songs ??
            const [];
      case 'playlist':
        final playlist = _store.byId(value);
        return playlist == null ? const [] : PlaylistStore.songsOf(playlist, {for (final s in _library) s.path: s});
      case 'search':
        final words = sortKey(value).split(RegExp(r'\s+')).where((w) => w.isNotEmpty).toList();
        if (words.isEmpty) return const [];
        return _library
            .where((s) {
              final text = sortKey('${s.title} ${s.artist} ${s.album}');
              return words.every(text.contains);
            })
            .take(searchLimit)
            .toList();
    }
    return const [];
  }

  /// Cola para el id de una canción: su carpeta y la posición de la canción.
  (List<Song>, int) queueFor(String mediaId) {
    final sep = mediaId.indexOf(_sep);
    if (sep < 0) return (const [], 0);
    final path = mediaId.substring(sep + 1);
    final songs = songsFor(mediaId.substring(0, sep));
    final index = songs.indexWhere((s) => s.path == path);
    return index < 0 ? (const [], 0) : (songs, index);
  }

  MediaItem? item(String mediaId) {
    final (songs, index) = queueFor(mediaId);
    return songs.isEmpty ? null : _song(mediaId.substring(0, mediaId.indexOf(_sep)), songs[index]);
  }

  static String _count(int n) => '$n ${n == 1 ? 'canción' : 'canciones'}';

  static MediaItem _folder(String id, String title, [String? subtitle]) =>
      MediaItem(id: id, title: title, displaySubtitle: subtitle, playable: false);

  static MediaItem _song(String parent, Song s) => MediaItem(
        id: songId(parent, s),
        title: s.title,
        artist: s.artist,
        album: s.album,
        duration: s.duration,
        playable: true,
      );
}
