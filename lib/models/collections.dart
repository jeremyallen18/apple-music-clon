import '../utils/format.dart';
import 'song.dart';

/// Canciones agrupadas por álbum.
class Album {
  Album({required this.title, required this.artist, required this.songs});

  final String title;
  final String artist;

  /// Ordenadas por disco y número de pista.
  final List<Song> songs;

  /// Archivo del que se toma la portada.
  String get coverPath => songs.first.path;

  int? get year =>
      songs.map((s) => s.year).whereType<int>().fold<int?>(null, (max, y) => max == null || y > max ? y : max);

  Duration get totalDuration => songs.fold(Duration.zero, (sum, s) => sum + (s.duration ?? Duration.zero));
}

/// Canciones de un artista, con sus álbumes.
class Artist {
  Artist({required this.name, required this.songs, required this.albums});

  final String name;
  final List<Song> songs;
  final List<Album> albums;

  String get coverPath => albums.isNotEmpty ? albums.first.coverPath : songs.first.path;
}

/// Clave con la que [groupAlbums] junta las pistas de un mismo álbum.
String albumKey(Song s) {
  final owner = s.albumArtist ?? (s.album == kUnknownAlbum ? s.artist : '');
  return '${s.album.toLowerCase()}\u0000${owner.toLowerCase()}';
}

/// Las demás pistas de [songs] que [groupAlbums] pondría en el álbum de [song].
/// Vacío si no tiene álbum: "Álbum desconocido" junta sencillos sueltos.
List<Song> otherSongsOfAlbum(Song song, Iterable<Song> songs) {
  if (song.album == kUnknownAlbum) return const [];
  final key = albumKey(song);
  return [
    for (final s in songs)
      if (s.path != song.path && albumKey(s) == key) s
  ];
}

/// Agrupa por álbum. Un álbum con nombre junta las pistas de varios artistas
/// (recopilatorios); las pistas sin álbum se separan por artista.
List<Album> groupAlbums(List<Song> songs) {
  final key = _keyMemo();
  final groups = <String, List<Song>>{};
  for (final s in songs) {
    groups.putIfAbsent(albumKey(s), () => []).add(s);
  }

  final albums = groups.values.map((list) {
    list.sort((a, b) => _byTrack(a, b, key));
    final first = list.first;
    final artists = list.map((s) => s.artist).toSet();
    return Album(
      title: first.album,
      artist: first.albumArtist ?? (artists.length == 1 ? first.artist : 'Varios artistas'),
      songs: list,
    );
  }).toList();

  albums.sort((a, b) => _compareNames(a.title, b.title, kUnknownAlbum, key));
  return albums;
}

/// Agrupa por el artista de cada pista.
List<Artist> groupArtists(List<Song> songs) {
  final key = _keyMemo();
  final groups = <String, List<Song>>{};
  for (final s in songs) {
    groups.putIfAbsent(s.artist.toLowerCase(), () => []).add(s);
  }

  final artists = groups.values.map((list) {
    final albums = groupAlbums(list);
    return Artist(
      name: list.first.artist,
      albums: albums,
      // Canciones en el orden de sus álbumes.
      songs: [for (final a in albums) ...a.songs],
    );
  }).toList();

  artists.sort((a, b) => _compareNames(a.name, b.name, kUnknownArtist, key));
  return artists;
}

/// [orderKey] memorizada mientras dura un ordenamiento: cada texto se compara
/// muchas veces y así su clave se calcula una sola.
String Function(String) _keyMemo() {
  final cache = <String, String>{};
  return (text) => cache[text] ??= orderKey(text);
}

int _byTrack(Song a, Song b, [String Function(String) key = orderKey]) {
  final disc = (a.discNumber ?? 1).compareTo(b.discNumber ?? 1);
  if (disc != 0) return disc;
  final track = (a.trackNumber ?? 1 << 20).compareTo(b.trackNumber ?? 1 << 20);
  if (track != 0) return track;
  return key(a.title).compareTo(key(b.title));
}

/// Orden alfabético, con el valor "desconocido" al final.
int _compareNames(String a, String b, String unknown, [String Function(String) key = orderKey]) {
  if (a == unknown) return b == unknown ? 0 : 1;
  if (b == unknown) return -1;
  return key(a).compareTo(key(b));
}

/// Canciones de un género.
class Genre {
  Genre({required this.name, required this.songs});

  final String name;
  final List<Song> songs;
}

/// Canciones que están directamente dentro de una carpeta.
class Folder {
  Folder({required this.path, required this.songs});

  final String path;
  final List<Song> songs;

  String get name {
    final i = _lastSeparator(path);
    return i < 0 ? path : path.substring(i + 1);
  }

  /// Ruta de la carpeta que la contiene, para distinguir nombres repetidos.
  String get parent {
    final i = _lastSeparator(path);
    return i <= 0 ? '' : path.substring(0, i);
  }
}

/// Posición de la última barra ("/" o "\"), o -1.
int _lastSeparator(String path) {
  final a = path.lastIndexOf('/'), b = path.lastIndexOf(r'\');
  return a > b ? a : b;
}

/// Agrupa por género. Una canción con varios géneros aparece en cada uno.
List<Genre> groupGenres(List<Song> songs) {
  final groups = <String, List<Song>>{};
  final names = <String, String>{};
  for (final s in songs) {
    for (final g in s.genres.isEmpty ? const [kNoGenre] : s.genres) {
      final key = g.toLowerCase();
      names.putIfAbsent(key, () => g);
      groups.putIfAbsent(key, () => []).add(s);
    }
  }
  final genres = [
    for (final e in groups.entries) Genre(name: names[e.key]!, songs: e.value),
  ];
  final key = _keyMemo();
  genres.sort((a, b) => _compareNames(a.name, b.name, kNoGenre, key));
  return genres;
}

/// Agrupa por la carpeta que contiene cada archivo, ordenadas por ruta.
List<Folder> groupFolders(List<Song> songs) {
  final groups = <String, List<Song>>{};
  for (final s in songs) {
    groups.putIfAbsent(s.folder, () => []).add(s);
  }
  final folders = [
    for (final e in groups.entries) Folder(path: e.key, songs: e.value),
  ];
  final key = _keyMemo();
  folders.sort((a, b) => key(a.path).compareTo(key(b.path)));
  return folders;
}

/// Criterios de orden para listas de canciones.
enum SongSort {
  title('Título'),
  artist('Artista'),
  album('Álbum'),
  added('Agregadas recientemente'),
  duration('Duración'),
  plays('Más escuchadas');

  const SongSort(this.label);
  final String label;
}

/// Ordena [songs] según [sort]. Fecha, duración y reproducciones van de mayor
/// a menor; los textos, de la A a la Z. [reversed] invierte el resultado.
/// [plays] da el número de reproducciones de una ruta.
List<Song> sortSongs(List<Song> songs, SongSort sort, {bool reversed = false, int Function(String path)? plays}) {
  final key = _keyMemo();
  final keyed = [for (final s in songs) (s, key(s.title))];
  int byTitle((Song, String) a, (Song, String) b) => a.$2.compareTo(b.$2);
  final count = plays ?? (_) => 0;

  int compare((Song, String) a, (Song, String) b) {
    final x = a.$1, y = b.$1;
    final primary = switch (sort) {
      SongSort.title => 0,
      SongSort.artist => _compareNames(x.artist, y.artist, kUnknownArtist, key),
      SongSort.album => switch (_compareNames(x.album, y.album, kUnknownAlbum, key)) {
          0 => _byTrack(x, y, key),
          final byAlbum => byAlbum,
        },
      SongSort.added => y.addedMs.compareTo(x.addedMs),
      SongSort.duration => (y.duration ?? Duration.zero).compareTo(x.duration ?? Duration.zero),
      SongSort.plays => count(y.path).compareTo(count(x.path)),
    };
    return primary != 0 ? primary : byTitle(a, b);
  }

  keyed.sort(compare);
  final result = [for (final k in keyed) k.$1];
  return reversed ? result.reversed.toList() : result;
}
