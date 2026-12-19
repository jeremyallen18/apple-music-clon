import 'package:flutter/material.dart';

import '../models/playlist.dart';
import '../models/song.dart';
import '../services/library_index.dart';
import '../services/playlist_store.dart';
import '../utils/app_theme.dart';
import '../utils/format.dart';
import '../utils/theme_colors.dart';
import '../widgets/collection_view.dart';
import '../widgets/empty_state.dart';
import '../widgets/play_buttons.dart';
import '../widgets/playlist_cover.dart';
import '../widgets/playlist_dialogs.dart';
import '../widgets/song_actions.dart';
import '../widgets/song_tile.dart';
import 'song_picker_screen.dart';

/// Canciones de una lista: reproducir, agregar, reordenar y quitar.
class PlaylistScreen extends StatelessWidget {
  const PlaylistScreen({super.key, required this.playlistId});

  final String playlistId;

  static Route<void> route(String playlistId) =>
      MaterialPageRoute<void>(builder: (_) => PlaylistScreen(playlistId: playlistId));

  /// Abre el selector y agrega lo elegido a la lista.
  static Future<void> addSongsTo(BuildContext context, Playlist playlist) async {
    final picked = await Navigator.of(context).push<List<Song>>(MaterialPageRoute(
      builder: (_) => SongPickerScreen(
        title: 'Agregar a "${playlist.name}"',
        alreadyIn: playlist.paths.toSet(),
      ),
    ));
    if (picked != null && picked.isNotEmpty) playlists.addSongs(playlist, picked);
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge([playlists, libraryIndex]),
      builder: (context, _) {
        final playlist = playlists.byId(playlistId);
        if (playlist == null) {
          return Scaffold(
            appBar: AppBar(),
            body: const EmptyState(icon: Icons.queue_music_rounded, title: 'La lista ya no existe'),
          );
        }
        final songs = PlaylistStore.songsOf(playlist, libraryIndex.value);
        final missing = playlist.paths.length - songs.length;
        final cover = collectionCoverSize(context, widthFactor: 0.58, max: 280);
        final total = songs.fold(Duration.zero, (sum, s) => sum + (s.duration ?? Duration.zero));

        return CollectionScaffold(
          title: playlist.name,
          revealOffset: collectionRevealOffset(context, cover),
          actions: [
            IconButton(
              tooltip: 'Agregar canciones',
              icon: const Icon(Icons.add_rounded),
              onPressed: () => addSongsTo(context, playlist),
            ),
            PopupMenuButton<String>(
              tooltip: 'Más opciones',
              icon: const Icon(Icons.more_horiz_rounded),
              onSelected: (action) => _onMenu(context, action, playlist, songs),
              itemBuilder: (_) => [
                if (songs.isNotEmpty) _menuItem('queue', Icons.queue_music_rounded, 'Opciones de cola…'),
                if (!playlist.isFavorites) _menuItem('rename', Icons.edit_outlined, 'Cambiar nombre'),
                if (!playlist.isFavorites) _menuItem('delete', Icons.delete_outline_rounded, 'Eliminar lista'),
              ],
            ),
          ],
          slivers: [
            SliverToBoxAdapter(
              child: CollectionHeader(
                cover: CoverShadow(child: PlaylistCover(playlist: playlist, size: cover, radius: 12)),
                title: playlist.name,
                details: songs.isEmpty ? null : '${countLabel(songs.length)} · ${totalDurationLabel(total)}',
                buttons: songs.isEmpty
                    ? FilledButton.icon(
                        onPressed: () => addSongsTo(context, playlist),
                        icon: const Icon(Icons.add_rounded),
                        label: const Text('Agregar canciones'),
                      )
                    : PlayButtons(songs: songs),
                below: missing > 0
                    ? Padding(
                        padding: const EdgeInsets.only(top: 12),
                        child: Text(
                          '$missing ${missing == 1 ? 'canción no está disponible' : 'canciones no están disponibles'} en el teléfono',
                          textAlign: TextAlign.center,
                          style: AppText.footnote.copyWith(color: context.textMuted),
                        ),
                      )
                    : null,
              ),
            ),
            const SliverToBoxAdapter(child: SizedBox(height: 8)),
            if (songs.isEmpty)
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(32, 8, 32, 0),
                  child: Text(
                    playlist.isFavorites
                        ? 'Toca el corazón en el reproductor, o mantén presionada una canción, para guardarla aquí.'
                        : 'Agrega canciones con el botón +, o desde el menú de cualquier canción.',
                    textAlign: TextAlign.center,
                    style: AppText.callout.copyWith(color: context.textMuted),
                  ),
                ),
              )
            else
              SliverReorderableList(
                itemCount: songs.length,
                onReorderItem: (from, to) => playlists.move(playlist, songs, from, to),
                proxyDecorator: (child, index, animation) => AnimatedBuilder(
                  animation: animation,
                  builder: (context, child) => Material(
                    color: Theme.of(context).scaffoldBackgroundColor,
                    elevation: 8 * animation.value,
                    shadowColor: Colors.black54,
                    child: child,
                  ),
                  child: child,
                ),
                itemBuilder: (context, i) => _dismissible(context, playlist, songs, i),
              ),
          ],
        );
      },
    );
  }

  static PopupMenuItem<String> _menuItem(String value, IconData icon, String label) => PopupMenuItem(
        value: value,
        child: Row(children: [Icon(icon, size: 22), const SizedBox(width: 14), Text(label)]),
      );

  Widget _dismissible(BuildContext context, Playlist playlist, List<Song> songs, int i) {
    final song = songs[i];
    final error = Theme.of(context).colorScheme.error;
    return Dismissible(
      key: ValueKey(song.path),
      direction: DismissDirection.endToStart,
      background: ColoredBox(
        color: error,
        child: const Align(
          alignment: AlignmentDirectional.centerEnd,
          child: Padding(
            padding: EdgeInsetsDirectional.only(end: 24),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.playlist_remove_rounded, color: Colors.white),
                SizedBox(width: 8),
                Text('Quitar', style: TextStyle(color: Colors.white, fontWeight: FontWeight.w600)),
              ],
            ),
          ),
        ),
      ),
      onDismissed: (_) {
        playlists.removePath(playlist, song.path);
        showToast(
          ScaffoldMessenger.of(context),
          '"${song.title}" quitada de la lista',
          action: SnackBarAction(
            label: 'Deshacer',
            onPressed: () {
              playlists.addSongs(playlist, [song]);
              playlists.move(playlist, PlaylistStore.songsOf(playlist, libraryIndex.value), songs.length - 1, i);
            },
          ),
        );
      },
      child: SongTile(
        queue: songs,
        index: i,
        separator: i < songs.length - 1,
        trailingExtra: ReorderableDragStartListener(
          index: i,
          child: Semantics(
            label: 'Mover',
            child: Padding(
              padding: const EdgeInsets.fromLTRB(4, 12, 16, 12),
              child: Icon(Icons.drag_handle_rounded, color: context.textFaint),
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _onMenu(BuildContext context, String action, Playlist playlist, List<Song> songs) async {
    switch (action) {
      case 'rename':
        final name =
            await askPlaylistName(context, initial: playlist.name, title: 'Cambiar nombre', confirm: 'Guardar');
        if (name != null) playlists.rename(playlist, name);
      case 'queue':
        await showSongActions(context, songs, playlist.name);
      case 'delete':
        if (await confirmDeletePlaylist(context, playlist) && context.mounted) {
          Navigator.of(context).pop();
          playlists.delete(playlist);
        }
    }
  }
}
