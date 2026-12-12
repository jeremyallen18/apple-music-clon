import 'dart:io';

import 'package:audio_service/audio_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:musicplayer/models/song.dart';
import 'package:musicplayer/services/media_browser.dart';
import 'package:musicplayer/services/play_stats.dart';
import 'package:musicplayer/services/playlist_store.dart';

Song s(String title, String artist, String album, {int? track, int added = 0}) => Song(
      path: '/m/$title.mp3',
      title: title,
      artist: artist,
      album: album,
      trackNumber: track,
      addedMs: added,
    );

void main() {
  late Directory dir;
  late PlaylistStore store;
  late PlayStats stats;
  final library = [
    s('Canción', 'Ana', 'Uno', track: 2, added: 3),
    s('Bella', 'Ana', 'Uno', track: 1, added: 1),
    s('Zeta', 'Luis', 'Dos', added: 2),
  ];
  MediaBrowser browser() => MediaBrowser(library, store: store, stats: stats);

  setUp(() async {
    dir = Directory.systemTemp.createTempSync('browser_test');
    store = PlaylistStore(file: () async => File('${dir.path}/p.json'));
    stats = PlayStats(file: () async => File('${dir.path}/s.json'), saveDelay: Duration.zero);
    await store.load();
  });
  tearDown(() async {
    await store.flush();
    await stats.flush();
    dir.deleteSync(recursive: true);
  });

  test('la raíz tiene las cuatro carpetas, que no se reproducen', () {
    final root = browser().children(AudioService.browsableRootId);
    expect(root.map((m) => m.title), ['Canciones', 'Artistas', 'Álbumes', 'Listas']);
    expect(root.every((m) => m.playable == false), isTrue);
  });

  test('artista y álbum dan sus canciones en orden de pista', () {
    final b = browser();
    final artists = b.children(MediaBrowser.artistsId);
    expect(artists.map((m) => m.title), ['Ana', 'Luis']);
    final albums = b.children(MediaBrowser.albumsId);
    final uno = albums.firstWhere((m) => m.title == 'Uno');
    expect(b.children(uno.id).map((m) => m.title), ['Bella', 'Canción']);
    expect(b.children(artists.first.id).map((m) => m.title), ['Bella', 'Canción']);
  });

  test('elegir una canción arma la cola de su carpeta empezando por ella', () {
    final b = browser();
    final songs = b.children(MediaBrowser.songsId);
    expect(songs.map((m) => m.title), ['Bella', 'Canción', 'Zeta']);
    final (queue, index) = b.queueFor(songs[1].id);
    expect(queue.map((x) => x.title), ['Bella', 'Canción', 'Zeta']);
    expect(index, 1);
    expect(b.item(songs[2].id)?.title, 'Zeta');
    expect(b.queueFor('desconocido'), (const <Song>[], 0));
  });

  test('listas: Favoritos, automáticas y propias', () {
    store.toggleFavorite(library[2]);
    final mine = store.create('Viaje', songs: [library[0], library[1]]);
    stats.record(library[1].path);
    final b = browser();
    final lists = b.children(MediaBrowser.playlistsId);
    expect(lists.map((m) => m.title), ['Favoritos', 'Agregadas recientemente', 'Más escuchadas', 'Viaje']);
    expect(b.songsFor(MediaBrowser.playlistId(store.favorites.id)).map((x) => x.title), ['Zeta']);
    expect(b.songsFor(MediaBrowser.playlistId(mine.id)).map((x) => x.title), ['Canción', 'Bella']);
    expect(b.songsFor(MediaBrowser.recentlyAddedId).map((x) => x.title), ['Canción', 'Zeta', 'Bella']);
    expect(b.songsFor(MediaBrowser.mostPlayedId).map((x) => x.title), ['Bella']);
  });

  test('la búsqueda ignora acentos y mayúsculas y pide todas las palabras', () {
    final b = browser();
    expect(b.songsFor(MediaBrowser.searchId('cancion')).map((x) => x.title), ['Canción']);
    expect(b.songsFor(MediaBrowser.searchId('ANA uno')).map((x) => x.title), ['Bella', 'Canción']);
    expect(b.songsFor(MediaBrowser.searchId('ana dos')), isEmpty);
    expect(b.songsFor(MediaBrowser.searchId('   ')), isEmpty);
  });
}
