import 'package:flutter/material.dart';

import '../models/song.dart';
import '../services/player_controller.dart';
import '../utils/app_theme.dart';
import '../utils/format.dart';
import '../utils/theme_colors.dart';
import 'artwork.dart';
import 'list_rows.dart';
import 'now_playing_bars.dart';
import 'song_actions.dart';

/// Fila de una canción. Al tocarla reproduce [queue] desde [index]; al
/// mantenerla presionada (o con "⋯") muestra sus acciones.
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
    this.separator = true,
    this.linkAlbum = true,
    this.linkArtist = true,
  });

  final List<Song> queue;
  final int index;

  /// Si es false, muestra el número de pista en lugar de la portada.
  final bool showArtwork;

  /// Texto bajo el título; por defecto, el artista. Vacío: solo el título.
  final String? subtitle;

  /// Widget extra al final de la fila (por ejemplo, el control para reordenar).
  final Widget? trailingExtra;

  /// Línea fina bajo la fila.
  final bool separator;

  /// Si sus acciones ofrecen ir al álbum o al artista (no, si ya se está ahí).
  final bool linkAlbum;
  final bool linkArtist;

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder(
      valueListenable: player.nowPlaying,
      builder: (context, now, _) => _tile(context, now.path, now.playing),
    );
  }

  void _actions(BuildContext context, Song song) =>
      showSongActions(context, [song], song.title, linkAlbum: linkAlbum, linkArtist: linkArtist);

  Widget _tile(BuildContext context, String? currentPath, bool playing) {
    final song = queue[index];
    final isCurrent = song.path == currentPath;
    final accent = context.accent;
    final sub = subtitle ?? song.artist;
    const tabular = [FontFeature.tabularFigures()];

    final Widget leading;
    if (showArtwork) {
      leading = SizedBox.square(
        dimension: 48,
        child: Stack(
          fit: StackFit.expand,
          children: [
            Artwork(path: song.path, size: 48, radius: 6),
            if (isCurrent)
              DecoratedBox(
                decoration: BoxDecoration(color: Colors.black45, borderRadius: BorderRadius.circular(6)),
                child: Center(child: NowPlayingBars(playing: playing, color: Colors.white, size: 18)),
              ),
          ],
        ),
      );
    } else {
      leading = SizedBox(
        width: 24,
        child: Center(
          child: isCurrent
              ? NowPlayingBars(playing: playing, color: accent, size: 14)
              : Text(
                  song.trackNumber?.toString() ?? '–',
                  style: AppText.callout.copyWith(color: context.textMuted, fontFeatures: tabular),
                ),
        ),
      );
    }

    return InkWell(
      onTap: () => player.playQueue(queue, index),
      onLongPress: () => _actions(context, song),
      child: Padding(
        padding: const EdgeInsetsDirectional.only(start: 20),
        child: Row(
          children: [
            leading,
            SizedBox(width: showArtwork ? 14 : 16),
            Expanded(
              child: DecoratedBox(
                decoration: rowSeparator(context, show: separator),
                child: ConstrainedBox(
                  constraints: BoxConstraints(minHeight: showArtwork ? 64 : 52),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 6),
                    child: Row(
                      children: [
                        Expanded(
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                song.title,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: AppText.body.copyWith(
                                  color: isCurrent ? accent : null,
                                  fontWeight: isCurrent ? FontWeight.w600 : null,
                                ),
                              ),
                              if (sub.isNotEmpty) ...[
                                const SizedBox(height: 2),
                                Text(
                                  sub,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: AppText.subhead.copyWith(color: context.textMuted),
                                ),
                              ],
                            ],
                          ),
                        ),
                        if (song.duration != null)
                          Padding(
                            padding: const EdgeInsetsDirectional.only(start: 8),
                            child: Text(
                              formatDuration(song.duration!),
                              style: AppText.footnote.copyWith(color: context.textFaint, fontFeatures: tabular),
                            ),
                          ),
                        IconButton(
                          tooltip: 'Más opciones',
                          iconSize: 22,
                          color: context.textMuted,
                          icon: const Icon(Icons.more_horiz_rounded),
                          onPressed: () => _actions(context, song),
                        ),
                        if (trailingExtra != null) trailingExtra! else const SizedBox(width: 4),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
