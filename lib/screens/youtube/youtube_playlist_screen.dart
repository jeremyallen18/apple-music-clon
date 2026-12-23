import 'package:flutter/material.dart';

import '../../models/music_playlist.dart';
import '../../models/music_track.dart';
import '../../services/app_services.dart';
import '../../utils/app_theme.dart';
import '../../utils/format.dart';
import '../../utils/theme_colors.dart';
import '../../widgets/collection_view.dart';
import '../../widgets/common/status_views.dart';
import '../../widgets/music/net_artwork.dart';
import '../../widgets/music/track_tile.dart';
import '../../widgets/player/now_playing_bar.dart';
import 'now_playing_screen.dart';
import 'youtube_widgets.dart';

/// Canciones de una lista de YouTube (propia, "Me gusta" o de otro canal).
/// Muestra al instante lo guardado y lo actualiza con YouTube.
class YouTubePlaylistScreen extends StatefulWidget {
  const YouTubePlaylistScreen({super.key, required this.playlist});

  final MusicPlaylist playlist;

  @override
  State<YouTubePlaylistScreen> createState() => _YouTubePlaylistScreenState();
}

class _YouTubePlaylistScreenState extends State<YouTubePlaylistScreen> {
  @override
  void initState() {
    super.initState();
    // Después del primer cuadro: la carga avisa a la interfaz y no puede hacerlo a mitad de un build.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) youtubeLibrary.loadTracks(widget.playlist);
    });
  }

  void _play(List<MusicTrack> tracks, int index, {bool shuffle = false}) =>
      NowPlayingScreen.play(context, tracks, index,
          contextTitle: widget.playlist.title, contextPlaylistId: widget.playlist.playlistId, shuffle: shuffle);

  @override
  Widget build(BuildContext context) {
    final playlist = widget.playlist;
    return ListenableBuilder(
      listenable: youtubeLibrary,
      builder: (context, _) {
        final state = youtubeLibrary.tracksState(playlist.playlistId);
        final tracks = state.cached?.tracks ?? const <MusicTrack>[];
        final playable = tracks.where((t) => t.isPlayable).length;
        final total =
            tracks.fold(Duration.zero, (sum, t) => sum + (t.isPlayable ? t.duration ?? Duration.zero : Duration.zero));
        final cover = collectionCoverSize(context, widthFactor: 0.58, max: 280);
        final details = [
          if (tracks.isNotEmpty) countLabel(tracks.length),
          if (total > Duration.zero) totalDurationLabel(total),
        ].join(' · ');

        return CollectionScaffold(
          title: playlist.title,
          revealOffset: collectionRevealOffset(context, cover),
          bottomBar: const NowPlayingBar(standalone: true),
          actions: [
            IconButton(
              tooltip: 'Actualizar',
              icon: const Icon(Icons.refresh_rounded),
              onPressed: state.loading ? null : () => youtubeLibrary.loadTracks(playlist),
            ),
          ],
          slivers: [
            SliverToBoxAdapter(
              child: CollectionHeader(
                cover: CoverShadow(
                  child: NetArtwork(
                    thumbnails: playlist.thumbnails,
                    size: cover,
                    radius: 12,
                    icon: playlist.kind == PlaylistKind.liked ? Icons.thumb_up_alt_rounded : Icons.queue_music_rounded,
                  ),
                ),
                title: playlist.title,
                subtitle: playlist.kind == PlaylistKind.liked ? null : playlist.owner,
                details: details,
                buttons: playable == 0
                    ? null
                    : Row(
                        children: [
                          Expanded(
                            child: FilledButton.icon(
                              onPressed: () => _play(tracks, tracks.indexWhere((t) => t.isPlayable)),
                              icon: const Icon(Icons.play_arrow_rounded),
                              label: const Text('Reproducir'),
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: FilledButton.tonalIcon(
                              onPressed: () => _play(tracks, 0, shuffle: true),
                              icon: const Icon(Icons.shuffle_rounded),
                              label: const Text('Aleatorio'),
                            ),
                          ),
                        ],
                      ),
                below: _notice(context, state.cached?.syncedAt, state.loading, tracks.isNotEmpty),
              ),
            ),
            const SliverToBoxAdapter(child: SizedBox(height: 8)),
            if (tracks.isEmpty)
              SliverFillRemaining(
                hasScrollBody: false,
                child: state.loading
                    ? const LoadingView(message: 'Cargando canciones…')
                    : state.error != null
                        ? ErrorView(error: state.error!, onRetry: () => youtubeLibrary.loadTracks(playlist))
                        : Padding(
                            padding: const EdgeInsets.all(32),
                            child: Text(
                              'Esta lista no tiene canciones.',
                              textAlign: TextAlign.center,
                              style: AppText.callout.copyWith(color: context.textMuted),
                            ),
                          ),
              )
            else ...[
              if (state.error != null)
                SliverToBoxAdapter(
                  child: InlineNotice(
                    icon: Icons.cloud_off_rounded,
                    text: '${state.error!.message} Se muestran las canciones guardadas.',
                    action: TextButton(
                      onPressed: () => youtubeLibrary.loadTracks(playlist),
                      child: const Text('Reintentar'),
                    ),
                  ),
                ),
              SliverList.builder(
                itemCount: tracks.length,
                itemBuilder: (context, i) => TrackTile(
                  tracks: tracks,
                  index: i,
                  separator: i < tracks.length - 1,
                  onPlay: _play,
                ),
              ),
              if (playable < tracks.length)
                CollectionFooter(
                  '${tracks.length - playable} de ${countLabel(tracks.length)} no se pueden reproducir en la app.',
                ),
            ],
          ],
        );
      },
    );
  }

  /// "Actualizando…" o cuándo se descargaron las canciones que se ven.
  Widget? _notice(BuildContext context, DateTime? syncedAt, bool loading, bool hasTracks) {
    if (!hasTracks) return null;
    final text = loading
        ? 'Actualizando…'
        : syncedAt == null
            ? null
            : 'Actualizada: ${syncDateLabel(syncedAt)}';
    if (text == null) return null;
    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: Text(text, textAlign: TextAlign.center, style: AppText.footnote.copyWith(color: context.textMuted)),
    );
  }
}
