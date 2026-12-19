import 'package:flutter/foundation.dart';

import '../models/song.dart';

/// Canciones de la biblioteca por ruta. La actualiza la pantalla de biblioteca
/// tras cada escaneo; la usan las listas para convertir rutas en canciones.
final libraryIndex = ValueNotifier<Map<String, Song>>(const {});

/// Reemplaza una canción (por ejemplo, tras editar sus datos). La pantalla de
/// biblioteca escucha el cambio y actualiza sus pestañas y la caché.
void updateSong(Song song) => updateSongs([song]);

/// Como [updateSong], pero con un solo aviso para todas (por ejemplo, un álbum entero).
void updateSongs(Iterable<Song> songs) {
  final index = libraryIndex.value;
  final known = [
    for (final s in songs)
      if (index.containsKey(s.path)) s
  ];
  if (known.isEmpty) return;
  libraryIndex.value = {...index, for (final s in known) s.path: s};
}

/// [songs] con los datos más recientes de la biblioteca (por si se editaron).
List<Song> freshSongs(List<Song> songs) {
  final index = libraryIndex.value;
  return [for (final s in songs) index[s.path] ?? s];
}
