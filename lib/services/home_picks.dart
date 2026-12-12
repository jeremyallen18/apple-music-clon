import '../models/collections.dart';
import '../models/song.dart';

/// Saludo según la hora: mañana de 5 a 11, tarde de 12 a 19, noche el resto.
String greetingFor(DateTime time) {
  final h = time.hour;
  if (h >= 5 && h < 12) return 'Buenos días';
  if (h >= 12 && h < 20) return 'Buenas tardes';
  return 'Buenas noches';
}

/// Lo que muestra Inicio, calculado a partir de la biblioteca y las reproducciones.
/// Sin historial, se usan las novedades de la biblioteca.
class HomePicks {
  const HomePicks({
    required this.hasHistory,
    required this.recent,
    required this.topAlbums,
    required this.topArtists,
    required this.topSongs,
  });

  /// Hay al menos una reproducción contada.
  final bool hasHistory;

  /// Escuchadas hace poco (la más reciente primero); vacía sin historial.
  final List<Song> recent;

  /// Álbumes con más reproducciones; sin historial, los agregados más recientemente.
  final List<Album> topAlbums;

  /// Artistas con más reproducciones; sin historial, los que más canciones tienen.
  final List<Artist> topArtists;

  /// Canciones más escuchadas; sin historial, las agregadas más recientemente.
  final List<Song> topSongs;

  static const sectionLimit = 12;
  static const songLimit = 5;

  static HomePicks build(
    Iterable<Song> library, {
    required int Function(String path) plays,
    required DateTime? Function(String path) lastPlayed,
  }) {
    final songs = library.toList();
    final hasHistory = songs.any((s) => plays(s.path) > 0);
    int total(List<Song> list) => list.fold(0, (sum, s) => sum + plays(s.path));
    int newest(List<Song> list) => list.fold(0, (max, s) => s.addedMs > max ? s.addedMs : max);
    int lastMs(Song s) => lastPlayed(s.path)?.millisecondsSinceEpoch ?? 0;

    final recent = songs.where((s) => lastPlayed(s.path) != null).toList()
      ..sort((a, b) => lastMs(b).compareTo(lastMs(a)));

    final albums = groupAlbums(songs).where((a) => a.title != kUnknownAlbum).toList();
    if (hasHistory) {
      albums.removeWhere((a) => total(a.songs) == 0);
      albums.sort((a, b) => total(b.songs).compareTo(total(a.songs)));
    } else {
      albums.sort((a, b) => newest(b.songs).compareTo(newest(a.songs)));
    }

    final artists = groupArtists(songs).where((a) => a.name != kUnknownArtist).toList();
    if (hasHistory) {
      artists.removeWhere((a) => total(a.songs) == 0);
      artists.sort((a, b) => total(b.songs).compareTo(total(a.songs)));
    } else {
      artists.sort((a, b) => b.songs.length.compareTo(a.songs.length));
    }

    final List<Song> topSongs;
    if (hasHistory) {
      topSongs = songs.where((s) => plays(s.path) > 0).toList()
        ..sort((a, b) {
          final byCount = plays(b.path).compareTo(plays(a.path));
          return byCount != 0 ? byCount : lastMs(b).compareTo(lastMs(a));
        });
    } else {
      topSongs = List.of(songs)..sort((a, b) => b.addedMs.compareTo(a.addedMs));
    }

    return HomePicks(
      hasHistory: hasHistory,
      recent: recent.take(sectionLimit).toList(),
      topAlbums: albums.take(sectionLimit).toList(),
      topArtists: artists.take(sectionLimit).toList(),
      topSongs: topSongs.take(songLimit).toList(),
    );
  }
}
