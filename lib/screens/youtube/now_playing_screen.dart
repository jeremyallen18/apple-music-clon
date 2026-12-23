import 'package:flutter/material.dart';

import '../../main.dart';
import '../../models/music_track.dart';
import '../../services/app_services.dart';
import '../../services/playback/playback_queue.dart';
import '../../services/playback/youtube_music_handoff.dart';
import '../../utils/format.dart';
import '../../utils/layout.dart';
import '../../utils/theme_colors.dart';
import '../../widgets/list_rows.dart';
import '../../widgets/music/net_artwork.dart';
import '../../widgets/player/youtube_embedded_player.dart';

/// Reproduciendo: el reproductor oficial de YouTube arriba, visible y sin nada
/// encima, y debajo los datos de la canción y lo que sigue en la cola.
/// Al cerrar esta pantalla el video se detiene (sin segundo plano).
class NowPlayingScreen extends StatelessWidget {
  const NowPlayingScreen({super.key, required this.queue, this.autoPlay = true, this.playerBuilder});

  final PlaybackQueue queue;
  final bool autoPlay;

  /// Solo para pruebas: reemplaza el reproductor (que necesita un WebView).
  final WidgetBuilder? playerBuilder;

  /// Reproduce [tracks] desde [index] y abre el reproductor.
  static Future<void> play(
    BuildContext context,
    List<MusicTrack> tracks,
    int index, {
    String? contextTitle,
    String? contextPlaylistId,
    bool shuffle = false,
  }) {
    playbackQueue.playTracks(tracks, index,
        contextTitle: contextTitle, contextPlaylistId: contextPlaylistId, shuffle: shuffle);
    return open(context);
  }

  /// Abre el reproductor con la cola actual. Con [autoPlay] en false (al
  /// volver desde la barra inferior) el video queda listo donde se dejó.
  static Future<void> open(BuildContext context, {bool autoPlay = true}) => Navigator.of(context).push(
        MaterialPageRoute<void>(
          fullscreenDialog: true,
          builder: (_) => AlwaysDark(
            child: NowPlayingScreen(queue: playbackQueue, autoPlay: autoPlay, playerBuilder: debugPlayerBuilder),
          ),
        ),
      );

  /// Solo para pruebas: reproductor de reemplazo para las pantallas abiertas con [open].
  @visibleForTesting
  static WidgetBuilder? debugPlayerBuilder;

  @override
  Widget build(BuildContext context) {
    final player = playerBuilder?.call(context) ?? YouTubeEmbeddedPlayer(queue: queue, autoPlay: autoPlay);
    return Scaffold(
      backgroundColor: Colors.black,
      body: SafeArea(
        bottom: false,
        child: Column(
          children: [
            _TopBar(onClose: () => Navigator.of(context).pop()),
            Expanded(
              child: LayoutBuilder(builder: (context, constraints) {
                return context.isLandscape ? _landscape(constraints, player) : _portrait(constraints, player);
              }),
            ),
          ],
        ),
      ),
    );
  }

  Widget _portrait(BoxConstraints constraints, Widget player) {
    return Column(
      children: [
        // De lado a lado: en cualquier teléfono pasa de los 200 puntos de alto.
        SizedBox(width: constraints.maxWidth, child: player),
        Expanded(child: _Details(queue: queue)),
      ],
    );
  }

  Widget _landscape(BoxConstraints constraints, Widget player) {
    // El más grande que quepa en el alto, sin bajar del mínimo de YouTube.
    final byHeight = (constraints.maxHeight - 16) * YouTubeEmbeddedPlayer.aspectRatio;
    final width = byHeight.clamp(YouTubeEmbeddedPlayer.minWidth, constraints.maxWidth * 0.62);
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 8, 16),
          child: SizedBox(width: width, child: player),
        ),
        Expanded(child: _Details(queue: queue)),
      ],
    );
  }
}

class _TopBar extends StatelessWidget {
  const _TopBar({required this.onClose});

  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 52,
      child: Row(
        children: [
          IconButton(
            tooltip: 'Cerrar el reproductor',
            iconSize: 30,
            icon: const Icon(Icons.keyboard_arrow_down_rounded),
            onPressed: onClose,
          ),
          Expanded(
            child: Text('Reproduciendo', textAlign: TextAlign.center, style: AppText.headline.copyWith(fontSize: 17)),
          ),
          const SizedBox(width: 48),
        ],
      ),
    );
  }
}

/// Datos de la canción, aviso de error, anterior/siguiente y la cola.
class _Details extends StatelessWidget {
  const _Details({required this.queue});

  final PlaybackQueue queue;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: queue,
      builder: (context, _) {
        final track = queue.current;
        final upcoming = queue.upcoming;
        final error = queue.error;
        return CustomScrollView(
          slivers: [
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(20, 18, 20, 4),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (track != null) ...[
                      Semantics(
                        header: true,
                        child: Text(track.title, maxLines: 2, overflow: TextOverflow.ellipsis, style: AppText.title3),
                      ),
                      if (track.artistLabel != null) ...[
                        const SizedBox(height: 4),
                        Text(track.artistLabel!,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: AppText.callout.copyWith(color: context.textSecondary)),
                      ],
                    ],
                    if (queue.contextTitle != null) ...[
                      const SizedBox(height: 10),
                      Text(
                        'Reproduciendo desde: ${queue.contextTitle}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppText.footnote.copyWith(color: context.textMuted),
                      ),
                    ],
                    if (error != null) ...[
                      const SizedBox(height: 14),
                      _ErrorBox(message: error.message, onSkip: queue.hasNext ? queue.next : null),
                    ],
                    const SizedBox(height: 16),
                    Row(
                      children: [
                        Expanded(
                          child: OutlinedButton.icon(
                            onPressed: queue.hasPrevious ? queue.previous : null,
                            icon: const Icon(Icons.skip_previous_rounded),
                            label: const Text('Anterior'),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: OutlinedButton.icon(
                            onPressed: queue.hasNext ? queue.next : null,
                            icon: const Icon(Icons.skip_next_rounded),
                            label: const Text('Siguiente'),
                          ),
                        ),
                      ],
                    ),
                    if (track != null && track.isPlayable) ...[
                      const SizedBox(height: 8),
                      _ContinueElsewhere(track: track),
                    ],
                    const SizedBox(height: 6),
                    Text(
                      'Aquí la reproducción se detiene al salir de esta pantalla o de la app. '
                      'Para escuchar en segundo plano, sigue en Brave o en la app de YouTube Music '
                      '(en YouTube Music requiere YouTube Premium).',
                      style: AppText.caption.copyWith(color: context.textFaint),
                    ),
                  ],
                ),
              ),
            ),
            if (upcoming.isNotEmpty) ...[
              const SliverToBoxAdapter(
                child: Padding(
                  padding: EdgeInsets.fromLTRB(20, 20, 20, 6),
                  child: Text('A continuación', style: AppText.title3),
                ),
              ),
              SliverList.builder(
                itemCount: upcoming.length,
                itemBuilder: (context, i) => _UpcomingRow(
                  track: upcoming[i],
                  onTap: () => queue.jumpTo(queue.index + 1 + i),
                  separator: i < upcoming.length - 1,
                ),
              ),
            ],
            SliverToBoxAdapter(child: SizedBox(height: MediaQuery.paddingOf(context).bottom + 24)),
          ],
        );
      },
    );
  }
}

/// Seguir escuchando fuera de la app, donde sí hay segundo plano: en Brave
/// (music.youtube.com) o en la app oficial de YouTube Music. Se pasa la canción
/// y su lista, si la hay. Al abrirse, esta app queda detrás y su reproductor se
/// pausa solo.
class _ContinueElsewhere extends StatelessWidget {
  const _ContinueElsewhere({required this.track});

  final MusicTrack track;

  static final Future<bool> _brave = isBraveInstalled();

  Future<void> _open(BuildContext context, Future<bool> Function() open, String failure, {String? app}) async {
    final messenger = ScaffoldMessenger.of(context);
    if (!await open()) {
      messenger.showSnackBar(SnackBar(content: Text(failure)));
    } else if (app != null) {
      // Para ofrecer controlarla desde aquí (barra inferior).
      externalPlayback.handedOff(app);
    }
  }

  @override
  Widget build(BuildContext context) {
    final playlistId = playbackQueue.contextPlaylistId;
    return FutureBuilder<bool>(
      future: _brave,
      builder: (context, snapshot) {
        final brave = snapshot.data ?? false;
        return Row(
          children: [
            Expanded(
              child: FilledButton.tonalIcon(
                onPressed: () => _open(
                  context,
                  () => openInBrowser(track, playlistId: playlistId),
                  'No se pudo abrir el navegador.',
                  app: brave ? 'Brave' : null,
                ),
                icon: const Icon(Icons.public_rounded),
                label: Text(brave ? 'Seguir en Brave' : 'Seguir en el navegador'),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: TextButton.icon(
                onPressed: () => _open(
                  context,
                  () => openInYouTubeMusic(track, playlistId: playlistId),
                  'No se pudo abrir YouTube Music.',
                  app: 'YouTube Music',
                ),
                icon: const Icon(Icons.open_in_new_rounded),
                label: const Text('YouTube Music'),
              ),
            ),
          ],
        );
      },
    );
  }
}

class _ErrorBox extends StatelessWidget {
  const _ErrorBox({required this.message, this.onSkip});

  final String message;
  final VoidCallback? onSkip;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(14, 10, 8, 10),
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.errorContainer,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        children: [
          Icon(Icons.error_outline_rounded, color: Theme.of(context).colorScheme.onErrorContainer),
          const SizedBox(width: 10),
          Expanded(
            child:
                Text(message, style: AppText.footnote.copyWith(color: Theme.of(context).colorScheme.onErrorContainer)),
          ),
          if (onSkip != null) TextButton(onPressed: onSkip, child: const Text('Siguiente')),
        ],
      ),
    );
  }
}

class _UpcomingRow extends StatelessWidget {
  const _UpcomingRow({required this.track, required this.onTap, required this.separator});

  final MusicTrack track;
  final VoidCallback onTap;
  final bool separator;

  @override
  Widget build(BuildContext context) {
    final playable = track.isPlayable;
    return Opacity(
      opacity: playable ? 1 : 0.45,
      child: NavRow(
        leading: NetArtwork(thumbnails: track.thumbnails, size: 44, radius: 6),
        leadingSize: 44,
        title: track.title,
        subtitle: playable ? track.artistLabel : 'No disponible',
        showChevron: false,
        separator: separator,
        trailing: track.duration == null
            ? null
            : Text(formatDuration(track.duration!), style: AppText.footnote.copyWith(color: context.textFaint)),
        onTap: playable ? onTap : null,
      ),
    );
  }
}
