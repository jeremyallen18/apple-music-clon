import 'package:flutter/material.dart';

import '../models/song.dart';
import '../utils/app_theme.dart';
import '../utils/format.dart';
import '../utils/theme_colors.dart';
import '../widgets/artwork.dart';
import '../widgets/collection_view.dart';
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
    this.colors,
    this.listenable,
    this.songSubtitle,
    this.emptyText = 'No hay canciones',
  });

  final String title;
  final String? subtitle;

  /// Ícono del encabezado; si es null, se usa la portada de la primera canción.
  final IconData? icon;

  /// Degradado detrás del ícono (listas automáticas). Si es null, fondo gris.
  final List<Color>? colors;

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
        final size = collectionCoverSize(context, widthFactor: 0.5, max: 220);
        final total = list.fold(Duration.zero, (sum, s) => sum + (s.duration ?? Duration.zero));
        final Widget cover;
        if (icon != null || list.isEmpty) {
          cover = Container(
            width: size,
            height: size,
            decoration: BoxDecoration(
              color: colors == null ? context.placeholder : null,
              gradient: colors == null
                  ? null
                  : LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: colors!),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Icon(
              icon ?? Icons.music_note_rounded,
              size: size * 0.42,
              color: colors == null ? context.textMuted : Colors.white,
            ),
          );
        } else {
          cover = Artwork(path: list.first.path, size: size, radius: 12);
        }

        return CollectionScaffold(
          title: title,
          revealOffset: collectionRevealOffset(context, size),
          actions: [
            if (list.isNotEmpty)
              IconButton(
                tooltip: 'Más opciones',
                icon: const Icon(Icons.more_horiz_rounded),
                onPressed: () => showSongActions(context, list, title),
              ),
          ],
          slivers: [
            SliverToBoxAdapter(
              child: CollectionHeader(
                cover: CoverShadow(child: cover),
                title: title,
                details: list.isEmpty ? null : '${countLabel(list.length)} · ${totalDurationLabel(total)}',
                buttons: list.isEmpty ? null : PlayButtons(songs: list),
                below: subtitle == null && list.isNotEmpty
                    ? null
                    : Padding(
                        padding: const EdgeInsets.only(top: 12),
                        child: Text(
                          list.isEmpty ? emptyText : subtitle!,
                          textAlign: TextAlign.center,
                          style: (list.isEmpty ? AppText.callout : AppText.footnote).copyWith(color: context.textMuted),
                        ),
                      ),
              ),
            ),
            const SliverToBoxAdapter(child: SizedBox(height: 8)),
            SliverList.builder(
              itemCount: list.length,
              itemBuilder: (context, i) => SongTile(
                queue: list,
                index: i,
                subtitle: songSubtitle?.call(list[i]),
                separator: i < list.length - 1,
              ),
            ),
          ],
        );
      },
    );
  }
}
