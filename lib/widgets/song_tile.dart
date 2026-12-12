import 'package:flutter/material.dart';

import '../utils/theme_colors.dart';
import '../main.dart';
import '../models/song.dart';
import '../services/player_controller.dart';
import '../utils/format.dart';
import 'artwork.dart';
import 'song_actions.dart';

/// Fila de una canción. Al tocarla reproduce [queue] desde [index].
/// Resalta la canción actual escuchando solo [PlayerController.nowPlaying]:
/// la lista que la contiene no necesita reconstruirse con el reproductor.
class SongTile extends StatelessWidget {
  const SongTile({
    super.key,
    required this.queue,
    required this.index,
    this.showArtwork = true,
    this.subtitle,
    this.trailingExtra,
  });

  final List<Song> queue;
  final int index;

  /// Si es false, muestra el número de pista en lugar de la portada.
  final bool showArtwork;
  final String? subtitle;

  /// Widget extra al final de la fila (por ejemplo, el control para reordenar).
  final Widget? trailingExtra;

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder(
      valueListenable: player.nowPlaying,
      builder: (context, now, _) => _tile(context, now.path, now.playing),
    );
  }

  Widget _tile(BuildContext context, String? currentPath, bool playing) {
    final song = queue[index];
    final isCurrent = song.path == currentPath;
    return ListTile(
      leading: showArtwork
          ? Artwork(path: song.path)
          : SizedBox(
              width: 28,
              child: Text(
                song.trackNumber?.toString() ?? '–',
                textAlign: TextAlign.center,
                style: TextStyle(color: isCurrent ? kAccent : context.textSubtle),
              ),
            ),
      title: Text(
        song.title,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: TextStyle(
          color: isCurrent ? kAccent : null,
          fontWeight: isCurrent ? FontWeight.w600 : null,
        ),
      ),
      subtitle: Text(subtitle ?? song.artist, maxLines: 1, overflow: TextOverflow.ellipsis),
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (isCurrent && playing)
            const Icon(Icons.graphic_eq_rounded, color: kAccent)
          else if (song.duration != null)
            Text(formatDuration(song.duration!), style: TextStyle(color: context.textSubtle)),
          IconButton(
            tooltip: 'Más opciones',
            icon: Icon(Icons.more_vert_rounded, color: context.textSubtle),
            onPressed: () => showSongActions(context, [song], song.title),
          ),
          if (trailingExtra != null) trailingExtra!,
        ],
      ),
      contentPadding: const EdgeInsets.only(left: 16, right: 4),
      onTap: () => player.playQueue(queue, index),
      onLongPress: () => showSongActions(context, [song], song.title),
    );
  }
}
