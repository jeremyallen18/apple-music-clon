import 'package:flutter/material.dart';

import '../models/song.dart';
import '../screens/album_screen.dart';
import '../screens/artist_screen.dart';
import '../screens/edit_tags_screen.dart';
import '../services/player_controller.dart';
import '../services/playlist_store.dart';
import '../services/tag_editor.dart';
import '../utils/theme_colors.dart';
import 'app_sheet.dart';
import 'artwork.dart';
import 'playlist_dialogs.dart';

/// Aviso breve al pie de la pantalla, reemplazando el anterior.
void showToast(ScaffoldMessengerState messenger, String text, {SnackBarAction? action}) {
  messenger
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(
      content: Text(text),
      action: action,
      duration: Duration(seconds: action == null ? 2 : 4),
    ));
}

/// Menú con acciones de cola y listas para una o varias canciones.
/// [label] describe lo que se agrega (título de la canción, del álbum, etc.).
/// Con una sola canción ofrece ir a su álbum y a su artista, salvo que
/// [linkAlbum] o [linkArtist] digan que ya se está ahí.
Future<void> showSongActions(
  BuildContext context,
  List<Song> songs,
  String label, {
  bool linkAlbum = true,
  bool linkArtist = true,
}) {
  if (songs.isEmpty) return Future.value();
  final messenger = ScaffoldMessenger.of(context);
  final navigator = Navigator.of(context);
  final single = songs.length == 1 ? songs.single : null;
  final album = single != null && linkAlbum ? AlbumScreen.albumOf(single) : null;
  final artist = single != null && linkArtist ? ArtistScreen.artistNamed(single.artist) : null;

  return showAppSheet<void>(
    context,
    builder: (sheetContext) {
      void run(VoidCallback action) {
        Navigator.pop(sheetContext);
        action();
      }

      return Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SheetHeader(
            leading: Artwork(path: songs.first.path, size: 52, radius: 8),
            title: label,
            subtitle: single?.artist ?? '${songs.length} canciones',
          ),
          const SheetDivider(),
          if (single != null)
            Builder(builder: (_) {
              final liked = playlists.isFavorite(single.path);
              return SheetAction(
                icon: liked ? Icons.favorite_rounded : Icons.favorite_border_rounded,
                iconColor: liked ? context.accent : null,
                label: liked ? 'Quitar de Favoritos' : 'Agregar a Favoritos',
                onTap: () => run(() {
                  playlists.toggleFavorite(single);
                  showToast(messenger, liked ? 'Quitada de Favoritos' : 'Agregada a Favoritos');
                }),
              );
            }),
          SheetAction(
            icon: Icons.playlist_play_rounded,
            label: 'Reproducir a continuación',
            onTap: () => run(() {
              player.playNext(songs);
              showToast(messenger, 'Sonará a continuación');
            }),
          ),
          SheetAction(
            icon: Icons.playlist_add_rounded,
            label: 'Agregar a la cola',
            onTap: () => run(() {
              player.addToQueue(songs);
              showToast(messenger, 'Agregado a la cola');
            }),
          ),
          SheetAction(
            icon: Icons.library_add_outlined,
            label: 'Agregar a una lista…',
            onTap: () => run(() => showAddToPlaylist(context, songs)),
          ),
          if (album != null || artist != null || (single != null && TagEditor.canEdit(single.path)))
            const SheetDivider(),
          if (album != null)
            SheetAction(
              icon: Icons.album_outlined,
              label: 'Ir al álbum',
              onTap: () => run(() => navigator.push(AlbumScreen.route(album))),
            ),
          if (artist != null)
            SheetAction(
              icon: Icons.person_outline_rounded,
              label: 'Ir al artista',
              onTap: () => run(() => navigator.push(ArtistScreen.route(artist))),
            ),
          if (single != null && TagEditor.canEdit(single.path))
            SheetAction(
              icon: Icons.edit_outlined,
              label: 'Editar datos',
              onTap: () => run(() => EditTagsScreen.open(context, single)),
            ),
        ],
      );
    },
  );
}
