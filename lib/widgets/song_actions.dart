import 'package:flutter/material.dart';

import '../main.dart';
import '../models/song.dart';
import '../screens/edit_tags_screen.dart';
import '../services/player_controller.dart';
import '../services/playlist_store.dart';
import '../services/tag_editor.dart';
import 'playlist_dialogs.dart';

/// Menú con acciones de cola y listas para una o varias canciones.
/// [label] describe lo que se agrega (título de la canción, del álbum, etc.).
Future<void> showSongActions(BuildContext context, List<Song> songs, String label) {
  final messenger = ScaffoldMessenger.of(context);
  void done(String text) {
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(text), duration: const Duration(seconds: 2)));
  }

  return showModalBottomSheet<void>(
    context: context,
    showDragHandle: true,
    builder: (sheetContext) => SafeArea(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
            child: Text(label,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
          ),
          if (songs.length == 1)
            Builder(builder: (_) {
              final song = songs.single;
              final liked = playlists.isFavorite(song.path);
              return ListTile(
                leading:
                    Icon(liked ? Icons.favorite_rounded : Icons.favorite_border_rounded, color: liked ? kAccent : null),
                title: Text(liked ? 'Quitar de Favoritos' : 'Agregar a Favoritos'),
                onTap: () {
                  Navigator.pop(sheetContext);
                  playlists.toggleFavorite(song);
                  done(liked ? 'Quitada de Favoritos' : 'Agregada a Favoritos');
                },
              );
            }),
          ListTile(
            leading: const Icon(Icons.playlist_play_rounded),
            title: const Text('Reproducir a continuación'),
            onTap: () {
              Navigator.pop(sheetContext);
              player.playNext(songs);
              done('Sonará a continuación');
            },
          ),
          ListTile(
            leading: const Icon(Icons.playlist_add_rounded),
            title: const Text('Agregar a la cola'),
            onTap: () {
              Navigator.pop(sheetContext);
              player.addToQueue(songs);
              done('Agregado a la cola');
            },
          ),
          ListTile(
            leading: const Icon(Icons.library_add_rounded),
            title: const Text('Agregar a una lista…'),
            onTap: () {
              Navigator.pop(sheetContext);
              showAddToPlaylist(context, songs);
            },
          ),
          if (songs.length == 1 && TagEditor.canEdit(songs.single.path))
            ListTile(
              leading: const Icon(Icons.edit_rounded),
              title: const Text('Editar datos'),
              onTap: () {
                Navigator.pop(sheetContext);
                EditTagsScreen.open(context, songs.single);
              },
            ),
        ],
      ),
    ),
  );
}
