import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:musicplayer/models/song.dart';
import 'package:musicplayer/services/playlist_store.dart';

Song s(String name) => Song(path: '/m/$name.mp3', title: name, artist: 'X', album: 'Y');

void main() {
  late Directory dir;
  late File file;
  PlaylistStore newStore() => PlaylistStore(file: () async => file);

  setUp(() {
    dir = Directory.systemTemp.createTempSync('playlists_test');
    file = File('${dir.path}/playlists.json');
  });
  tearDown(() => dir.deleteSync(recursive: true));

  test('crea, agrega sin duplicar, reordena, quita y persiste', () async {
    final store = newStore();
    await store.load();
    final p = store.create('  Viaje  ', songs: [s('a'), s('a')]);
    expect(p.name, 'Viaje');
    expect(p.paths, ['/m/a.mp3']);

    expect(store.addSongs(p, [s('a'), s('b'), s('c')]), 2);
    expect(store.addSongs(p, [s('b')]), 0);

    final library = {for (final x in [s('a'), s('b'), s('c')]) x.path: x};
    store.move(p, PlaylistStore.songsOf(p, library), 0, 2); // a al final
    expect(p.paths, ['/m/b.mp3', '/m/c.mp3', '/m/a.mp3']);
    store.move(p, PlaylistStore.songsOf(p, library), 1, 1); // sin cambio
    store.removePath(p, '/m/c.mp3');
    store.create('Ánimo');
    await store.flush();

    final reloaded = newStore();
    await reloaded.load();
    expect(reloaded.all.map((x) => x.name), ['Favoritos', 'Ánimo', 'Viaje']); // Favoritos fija; el resto sin acentos.
    final back = reloaded.byId(p.id)!;
    expect(back.paths, ['/m/b.mp3', '/m/a.mp3']);

    reloaded.rename(back, 'Ruta');
    reloaded.delete(reloaded.all.firstWhere((x) => x.name == 'Ánimo'));
    await reloaded.flush();
    final again = newStore();
    await again.load();
    expect(again.all.map((x) => x.name), ['Favoritos', 'Ruta']);
  });

  test('reordena bien aunque haya canciones no disponibles en medio', () {
    final store = newStore();
    final p = store.create('L', songs: [s('a'), s('falta'), s('b'), s('c')]);
    final library = {for (final x in [s('a'), s('b'), s('c')]) x.path: x};
    final visible = PlaylistStore.songsOf(p, library);
    expect(visible.map((x) => x.title), ['a', 'b', 'c']);
    store.move(p, visible, 2, 0); // c al principio
    expect(PlaylistStore.songsOf(p, library).map((x) => x.title), ['c', 'a', 'b']);
    expect(p.paths, contains('/m/falta.mp3')); // la que falta se conserva
  });

  test('Favoritos siempre existe, no se renombra ni elimina y persiste', () async {
    final store = newStore();
    await store.load();
    final fav = store.favorites;
    expect(store.all.first, same(fav));

    store.toggleFavorite(s('a'));
    store.toggleFavorite(s('b'));
    store.toggleFavorite(s('a')); // quitar
    expect(store.isFavorite('/m/b.mp3'), isTrue);
    expect(store.isFavorite('/m/a.mp3'), isFalse);

    store.rename(fav, 'Otro');
    store.delete(fav);
    store.create('Aaa'); // alfabéticamente antes, pero Favoritos sigue primero
    expect(store.all.map((x) => x.name), ['Favoritos', 'Aaa']);
    await store.flush();

    final again = newStore();
    await again.load();
    expect(again.favorites.paths, ['/m/b.mp3']);
  });

  test('un archivo dañado no rompe la carga', () async {
    file.writeAsStringSync('{no es json');
    final store = newStore();
    await store.load();
    expect(store.all.map((x) => x.name), ['Favoritos']); // Solo la lista fija.
  });
}
