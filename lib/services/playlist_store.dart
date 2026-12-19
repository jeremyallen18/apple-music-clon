import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';

import '../utils/format.dart';
import '../models/playlist.dart';
import '../models/song.dart';

/// Listas de reproducción guardadas en un archivo JSON de la app.
class PlaylistStore extends ChangeNotifier {
  PlaylistStore({Future<File> Function()? file}) : _file = file ?? _defaultFile {
    _ensureFavorites();
  }

  static Future<File> _defaultFile() async => File('${(await getApplicationSupportDirectory()).path}/playlists.json');

  final Future<File> Function() _file;
  List<Playlist> _items = [];
  Future<void> _pendingSave = Future.value();

  /// Favoritos primero; el resto por nombre.
  List<Playlist> get all => List.unmodifiable(_items);

  Playlist? byId(String id) => _items.where((p) => p.id == id).firstOrNull;

  // ---------- Favoritos ----------

  Playlist get favorites => byId(kFavoritesId)!;

  bool isFavorite(String path) => favorites.paths.contains(path);

  void toggleFavorite(Song song) {
    final paths = favorites.paths;
    if (!paths.remove(song.path)) paths.add(song.path);
    _changed();
  }

  void _ensureFavorites() {
    if (byId(kFavoritesId) == null) _items.add(Playlist(id: kFavoritesId, name: 'Favoritos'));
  }

  // ---------- Listas ----------

  Future<void> load() async {
    try {
      final file = await _file();
      if (await file.exists()) {
        final data = jsonDecode(await file.readAsString()) as Map<String, dynamic>;
        _items = [
          for (final j in data['playlists'] as List) Playlist.fromJson(j as Map<String, dynamic>),
        ];
      }
    } catch (e) {
      debugPrint('No se pudieron leer las listas: $e');
    }
    _ensureFavorites();
    _sort();
    notifyListeners();
  }

  Playlist create(String name, {List<Song> songs = const []}) {
    final playlist = Playlist(
      id: DateTime.now().microsecondsSinceEpoch.toString(),
      name: name.trim(),
      paths: _unique(songs.map((s) => s.path)),
    );
    _items.add(playlist);
    _changed();
    return playlist;
  }

  void rename(Playlist playlist, String name) {
    if (playlist.isFavorites) return;
    playlist.name = name.trim();
    _changed();
  }

  void delete(Playlist playlist) {
    if (playlist.isFavorites) return;
    _items.remove(playlist);
    _changed();
  }

  /// Agrega las canciones que no estén ya en la lista. Devuelve cuántas agregó.
  int addSongs(Playlist playlist, List<Song> songs) {
    final existing = playlist.paths.toSet();
    final added = _unique(songs.map((s) => s.path).where((p) => !existing.contains(p)));
    if (added.isEmpty) return 0;
    playlist.paths.addAll(added);
    _changed();
    return added.length;
  }

  void removePath(Playlist playlist, String path) {
    if (playlist.paths.remove(path)) _changed();
  }

  /// Mueve una canción; [newIndex] es la posición final, ya sin el elemento movido.
  /// Los índices son sobre [songsOf] (las disponibles), no sobre todas las rutas.
  void move(Playlist playlist, List<Song> visible, int oldIndex, int newIndex) {
    if (oldIndex == newIndex) return;
    final moved = visible[oldIndex].path;
    final target = visible[newIndex].path;
    playlist.paths.remove(moved);
    final at = playlist.paths.indexOf(target);
    playlist.paths.insert(newIndex > oldIndex ? at + 1 : at, moved);
    _changed();
  }

  /// Canciones de la lista que existen en [library], en orden.
  static List<Song> songsOf(Playlist playlist, Map<String, Song> library) => [
        for (final p in playlist.paths)
          if (library[p] != null) library[p]!,
      ];

  static List<String> _unique(Iterable<String> paths) => paths.toSet().toList();

  void _sort() => _items.sort((a, b) {
        if (a.isFavorites != b.isFavorites) return a.isFavorites ? -1 : 1;
        return orderKey(a.name).compareTo(orderKey(b.name));
      });

  void _changed() {
    _sort();
    notifyListeners();
    // Guardados en serie para que uno viejo nunca pise a uno nuevo.
    _pendingSave = _pendingSave.then((_) => _save());
  }

  Future<void> _save() async {
    try {
      final file = await _file();
      await file.parent.create(recursive: true);
      final tmp = File('${file.path}.tmp');
      await tmp.writeAsString(
          jsonEncode({
            'playlists': [for (final p in _items) p.toJson()]
          }),
          flush: true);
      await tmp.rename(file.path); // Reemplazo atómico: nunca queda a medias.
    } catch (e) {
      debugPrint('No se pudieron guardar las listas: $e');
    }
  }

  /// Espera a que terminen los guardados pendientes (útil en pruebas).
  Future<void> flush() => _pendingSave;
}

/// Instancia única para toda la app.
final playlists = PlaylistStore();
