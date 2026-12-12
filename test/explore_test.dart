import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:musicplayer/models/collections.dart';
import 'package:musicplayer/models/song.dart';
import 'package:musicplayer/services/library_service.dart';
import 'package:musicplayer/services/play_stats.dart';

Song s(String title,
        {String artist = 'X',
        String album = 'Y',
        String dir = '/m',
        List<String> genres = const [],
        int added = 0,
        int secs = 0}) =>
    Song(
      path: '$dir/$title.mp3',
      title: title,
      artist: artist,
      album: album,
      genres: genres,
      addedMs: added,
      duration: Duration(seconds: secs),
    );

void main() {
  test('géneros: varios por canción, sin acentos en el orden y "Sin género" al final', () {
    final genres = groupGenres([
      s('a', genres: ['Rock', 'Pop']),
      s('b', genres: ['rock']),
      s('c'),
      s('d', genres: ['Électro']),
    ]);
    expect(genres.map((g) => g.name), ['Électro', 'Pop', 'Rock', kNoGenre]);
    expect(genres.firstWhere((g) => g.name == 'Rock').songs.map((x) => x.title), ['a', 'b']);
  });

  test('carpetas: agrupa por carpeta contenedora', () {
    final folders = groupFolders([s('a', dir: '/m/Rock'), s('b', dir: '/m/Jazz'), s('c', dir: '/m/Rock')]);
    expect(folders.map((f) => f.name), ['Jazz', 'Rock']);
    expect(folders.last.songs, hasLength(2));
    expect(folders.last.parent, '/m');
  });

  test('ordenar por título, artista, fecha, duración y reproducciones', () {
    final songs = [
      s('b', artist: 'Zeta', added: 3, secs: 100),
      s('Ángel', artist: 'Alfa', added: 1, secs: 300),
      s('c', artist: 'Alfa', added: 2, secs: 200),
    ];
    List<String> titles(SongSort sort, {bool reversed = false, int Function(String)? plays}) =>
        sortSongs(songs, sort, reversed: reversed, plays: plays).map((x) => x.title).toList();

    expect(titles(SongSort.title), ['Ángel', 'b', 'c']);
    expect(titles(SongSort.title, reversed: true), ['c', 'b', 'Ángel']);
    expect(titles(SongSort.artist), ['Ángel', 'c', 'b']); // Alfa (por título), luego Zeta
    expect(titles(SongSort.added), ['b', 'c', 'Ángel']); // más nuevas primero
    expect(titles(SongSort.duration), ['Ángel', 'c', 'b']); // más largas primero
    expect(titles(SongSort.plays, plays: (p) => p.contains('/c.') ? 5 : 0), ['c', 'Ángel', 'b']);
  });

  group('PlayStats', () {
    late Directory dir;
    setUp(() => dir = Directory.systemTemp.createTempSync('stats_test'));
    tearDown(() => dir.deleteSync(recursive: true));

    test('cuenta, ordena las más escuchadas y persiste', () async {
      final file = File('${dir.path}/play_stats.json');
      final stats = PlayStats(file: () async => file, saveDelay: Duration.zero);
      final a = s('a'), b = s('b'), c = s('c');
      stats.record(a.path, at: DateTime(2026, 1, 1));
      stats.record(b.path, at: DateTime(2026, 1, 2));
      stats.record(b.path, at: DateTime(2026, 1, 3));
      stats.record(c.path, at: DateTime(2026, 1, 5)); // empata con a; más reciente gana
      expect(stats.count(b.path), 2);
      expect(stats.mostPlayed([a, b, c, s('nunca')]).map((x) => x.title), ['b', 'c', 'a']);
      await stats.flush();

      final again = PlayStats(file: () async => file);
      await again.load();
      expect(again.count(b.path), 2);
      expect(again.lastPlayed(b.path), DateTime(2026, 1, 3));
    });
  });

  test('Song guarda géneros y fecha de alta en JSON', () {
    const song = Song(path: '/m/a.mp3', title: 'a', artist: 'b', album: 'c',
        genres: ['Rock', 'Pop'], modifiedMs: 5, addedMs: 2);
    final back = Song.fromJson(song.toJson());
    expect(back.genres, ['Rock', 'Pop']);
    expect(back.addedMs, 2);
    // Sin fecha de alta guardada, se usa la del archivo.
    expect(const Song(path: 'p', title: 't', artist: 'a', album: 'b', modifiedMs: 9).addedMs, 9);
  });

  test('un archivo modificado conserva su fecha de alta', () async {
    final dir = Directory.systemTemp.createTempSync('added_test');
    addTearDown(() => dir.deleteSync(recursive: true));
    final f = File('${dir.path}/uno.mp3')..writeAsStringSync('x');
    final (first, _) = await LibraryService.scan([dir.path]);
    final original = first.single.addedMs;

    f.writeAsStringSync('contenido distinto y más largo');
    f.setLastModifiedSync(DateTime.now().add(const Duration(days: 3)));
    final (second, changed) = await LibraryService.scan([dir.path], previous: first);
    expect(changed, isTrue);
    expect(second.single.addedMs, original);
    expect(second.single.modifiedMs, isNot(original));
  });
}
