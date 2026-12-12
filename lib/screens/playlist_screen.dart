import 'package:flutter/material.dart';

import '../utils/theme_colors.dart';
import '../models/playlist.dart';
import '../models/song.dart';
import '../services/library_index.dart';
import '../services/playlist_store.dart';
import '../widgets/mini_player.dart';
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
          return Scaffold(appBar: AppBar(), body: const Center(child: Text('La lista ya no existe')));
        }
        final songs = PlaylistStore.songsOf(playlist, libraryIndex.value);
        final missing = playlist.paths.length - songs.length;

        return Scaffold(
          appBar: AppBar(
            actions: [
              IconButton(
                tooltip: 'Agregar canciones',
                icon: const Icon(Icons.add_rounded),
                onPressed: () => addSongsTo(context, playlist),
              ),
              PopupMenuButton<String>(
                tooltip: 'Más opciones',
                onSelected: (action) => _onMenu(context, action, playlist, songs),
                itemBuilder: (_) => [
                  if (!playlist.isFavorites) const PopupMenuItem(value: 'rename', child: Text('Cambiar nombre')),
                  if (songs.isNotEmpty) const PopupMenuItem(value: 'queue', child: Text('Opciones de cola…')),
                  if (!playlist.isFavorites) const PopupMenuItem(value: 'delete', child: Text('Eliminar lista')),
                ],
              ),
            ],
          ),
          body: ReorderableListView.builder(
            buildDefaultDragHandles: false,
            padding: const EdgeInsets.only(bottom: 24),
            header: _Header(playlist: playlist, songs: songs, missing: missing),
            itemCount: songs.length,
            onReorderItem: (from, to) => playlists.move(playlist, songs, from, to),
            itemBuilder: (context, i) {
              final song = songs[i];
              return Dismissible(
                key: ValueKey(song.path),
                direction: DismissDirection.endToStart,
                background: Container(
                  alignment: Alignment.centerRight,
                  padding: const EdgeInsets.only(right: 24),
                  color: Colors.red.shade900,
                  child: const Icon(Icons.playlist_remove_rounded),
                ),
                onDismissed: (_) {
                  playlists.removePath(playlist, song.path);
                  ScaffoldMessenger.of(context)
                    ..hideCurrentSnackBar()
                    ..showSnackBar(SnackBar(
                      content: Text('"${song.title}" quitada de la lista'),
                      action: SnackBarAction(
                        label: 'Deshacer',
                        onPressed: () {
                          playlists.addSongs(playlist, [song]);
                          playlists.move(
                              playlist, PlaylistStore.songsOf(playlist, libraryIndex.value), songs.length - 1, i);
                        },
                      ),
                    ));
                },
                child: SongTile(
                  queue: songs,
                  index: i,
                  trailingExtra: ReorderableDragStartListener(
                    index: i,
                    child: Padding(
                      padding: const EdgeInsets.all(8),
                      child: Icon(Icons.drag_handle_rounded, color: context.textSubtle),
                    ),
                  ),
                ),
              );
            },
          ),
          bottomNavigationBar: const MiniPlayer(),
        );
      },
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

class _Header extends StatelessWidget {
  const _Header({required this.playlist, required this.songs, required this.missing});

  final Playlist playlist;
  final List<Song> songs;
  final int missing;

  @override
  Widget build(BuildContext context) {
    final minutes = songs.fold(Duration.zero, (sum, s) => sum + (s.duration ?? Duration.zero)).inMinutes;
    final details = [
      '${songs.length} ${songs.length == 1 ? 'canción' : 'canciones'}',
      if (minutes > 0) '$minutes min',
    ].join(' · ');

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
      child: Column(
        children: [
          LayoutBuilder(
            builder: (context, c) => PlaylistCover(
              playlist: playlist,
              size: (c.maxWidth * 0.6).clamp(120.0, 260.0),
              radius: 12,
            ),
          ),
          const SizedBox(height: 16),
          Text(playlist.name,
              textAlign: TextAlign.center, style: const TextStyle(fontSize: 22, fontWeight: FontWeight.bold)),
          const SizedBox(height: 4),
          Text(details, style: TextStyle(color: context.textMuted)),
          if (missing > 0)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Text(
                '$missing ${missing == 1 ? 'canción no está disponible' : 'canciones no están disponibles'} en el teléfono',
                textAlign: TextAlign.center,
                style: TextStyle(color: context.textFaint, fontSize: 13),
              ),
            ),
          const SizedBox(height: 16),
          if (songs.isEmpty)
            FilledButton.icon(
              onPressed: () => PlaylistScreen.addSongsTo(context, playlist),
              icon: const Icon(Icons.add_rounded),
              label: const Text('Agregar canciones'),
            )
          else
            PlayButtons(songs: songs),
        ],
      ),
    );
  }
}
