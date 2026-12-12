import 'package:flutter/material.dart';

import '../utils/theme_colors.dart';
import '../models/song.dart';
import '../widgets/artwork.dart';
import '../widgets/mini_player.dart';
import '../widgets/play_buttons.dart';
import '../widgets/song_actions.dart';
import '../widgets/song_tile.dart';

/// Lista de canciones con encabezado, botones de reproducción y menú de cola.
/// La usan géneros, carpetas y las listas automáticas.
class SongListScreen extends StatelessWidget {
  const SongListScreen({
    super.key,
    required this.title,
    required this.songs,
    this.subtitle,
    this.icon,
    this.listenable,
    this.songSubtitle,
    this.emptyText = 'No hay canciones',
  });

  final String title;
  final String? subtitle;

  /// Ícono del encabezado; si es null, se usa la portada de la primera canción.
  final IconData? icon;

  /// Devuelve las canciones; se vuelve a llamar cuando cambia [listenable].
  final List<Song> Function() songs;
  final Listenable? listenable;

  /// Subtítulo de cada fila (por defecto, el artista).
  final String Function(Song song)? songSubtitle;
  final String emptyText;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge([if (listenable != null) listenable!]),
      builder: (context, _) {
        final list = songs();
        return Scaffold(
          appBar: AppBar(
            actions: [
              if (list.isNotEmpty)
                IconButton(
                  tooltip: 'Más opciones',
                  icon: const Icon(Icons.more_vert_rounded),
                  onPressed: () => showSongActions(context, list, title),
                ),
            ],
          ),
          body: ListView.builder(
            padding: const EdgeInsets.only(bottom: 24),
            itemCount: list.length + 1,
            itemBuilder: (context, i) {
              if (i > 0) {
                final song = list[i - 1];
                return SongTile(queue: list, index: i - 1, subtitle: songSubtitle?.call(song));
              }
              return Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
                child: Column(
                  children: [
                    if (icon != null || list.isEmpty)
                      Container(
                        width: 140,
                        height: 140,
                        decoration: BoxDecoration(
                          color: context.placeholder,
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Icon(icon ?? Icons.music_note_rounded, size: 64, color: context.textSubtle),
                      )
                    else
                      Artwork(path: list.first.path, size: 160, radius: 12),
                    const SizedBox(height: 16),
                    Text(title,
                        textAlign: TextAlign.center, style: const TextStyle(fontSize: 22, fontWeight: FontWeight.bold)),
                    if (subtitle != null) ...[
                      const SizedBox(height: 4),
                      Text(subtitle!,
                          textAlign: TextAlign.center, style: TextStyle(color: context.textSubtle, fontSize: 13)),
                    ],
                    const SizedBox(height: 4),
                    Text('${list.length} ${list.length == 1 ? 'canción' : 'canciones'}',
                        style: TextStyle(color: context.textMuted)),
                    const SizedBox(height: 16),
                    if (list.isEmpty)
                      Text(emptyText, textAlign: TextAlign.center, style: TextStyle(color: context.textMuted))
                    else
                      PlayButtons(songs: list),
                  ],
                ),
              );
            },
          ),
          bottomNavigationBar: const MiniPlayer(),
        );
      },
    );
  }
}
