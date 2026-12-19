import 'package:flutter_test/flutter_test.dart';
import 'package:musicplayer/models/collections.dart';
import 'package:musicplayer/models/song.dart';

Song s(String title, String artist, String album, {int? track, int? disc, String? albumArtist}) =>
    Song(path: '/m/$title.mp3', title: title, artist: artist, album: album,
        trackNumber: track, discNumber: disc, albumArtist: albumArtist);

void main() {
  test('ordena pistas por disco y número', () {
    final albums = groupAlbums([
      s('C', 'A1', 'Disco', track: 1, disc: 2),
      s('B', 'A1', 'Disco', track: 2),
      s('A', 'A1', 'Disco', track: 1),
    ]);
    expect(albums, hasLength(1));
    expect(albums.single.songs.map((x) => x.title), ['A', 'B', 'C']);
    expect(albums.single.artist, 'A1');
  });

  test('un álbum con varios artistas es un recopilatorio', () {
    final albums = groupAlbums([s('X', 'Uno', 'Hits'), s('Y', 'Dos', 'Hits')]);
    expect(albums.single.artist, 'Varios artistas');
  });

  test('usa el artista del álbum si existe', () {
    final albums = groupAlbums([
      s('X', 'Uno', 'Hits', albumArtist: 'DJ'),
      s('Y', 'Dos', 'Hits', albumArtist: 'DJ'),
    ]);
    expect(albums.single.artist, 'DJ');
  });

  test('pistas sin álbum se separan por artista y van al final', () {
    final albums = groupAlbums([
      s('X', 'Uno', kUnknownAlbum),
      s('Y', 'Dos', kUnknownAlbum),
      s('Z', 'Uno', 'Zeta'),
    ]);
    expect(albums.map((a) => a.title), ['Zeta', kUnknownAlbum, kUnknownAlbum]);
  });

  test('agrupa artistas con sus álbumes', () {
    final artists = groupArtists([
      s('X', 'beta', 'B1'),
      s('Y', 'Alfa', 'A1'),
      s('Z', 'Alfa', 'A2'),
      s('W', kUnknownArtist, 'Q'),
    ]);
    expect(artists.map((a) => a.name), ['Alfa', 'beta', kUnknownArtist]);
    expect(artists.first.albums.map((a) => a.title), ['A1', 'A2']);
    expect(artists.first.songs, hasLength(2));
  });

  test('las demás pistas de un álbum son las que groupAlbums junta con ella', () {
    final songs = [
      s('X', 'Uno', 'Hits'),
      s('Y', 'Dos', 'hits'), // Recopilatorio: otro artista y otras mayúsculas.
      s('Z', 'Queen', 'Greatest Hits', albumArtist: 'Queen'),
      s('W', 'ABBA', 'Greatest Hits', albumArtist: 'ABBA'),
      s('V', 'Uno', kUnknownAlbum),
      s('U', 'Uno', kUnknownAlbum),
    ];
    expect(otherSongsOfAlbum(songs[0], songs).map((x) => x.title), ['Y']);
    expect(otherSongsOfAlbum(songs[2], songs), isEmpty); // Mismo nombre, otro artista del álbum.
    expect(otherSongsOfAlbum(songs[4], songs), isEmpty); // "Álbum desconocido" junta sencillos sueltos.
    for (final album in groupAlbums(songs).where((a) => a.title != kUnknownAlbum)) {
      for (final song in album.songs) {
        expect({song, ...otherSongsOfAlbum(song, songs)}, album.songs.toSet());
      }
    }
  });
}
