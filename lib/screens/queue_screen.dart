import 'package:flutter/material.dart';

import '../main.dart';
import '../services/animation_settings.dart';
import '../services/player_controller.dart';
import '../utils/format.dart';
import '../utils/layout.dart';
import '../widgets/artwork.dart';
import '../widgets/current_song_background.dart';
import '../widgets/now_playing_bars.dart';
import '../widgets/now_playing_pane.dart';
import '../widgets/transport.dart';
import 'lyrics_screen.dart';

/// Canción actual y cola "A continuación": reordenar, quitar y saltar.
/// Con el mismo fondo que el reproductor, del que se abre.
class QueueScreen extends StatelessWidget {
  const QueueScreen({super.key});

  static Route<void> route() => slideUpRoute(const QueueScreen());

  @override
  Widget build(BuildContext context) {
    return AlwaysDark(
      child: Scaffold(
        body: CurrentSongBackground(
          child: SafeArea(
            child: ListenableBuilder(
              listenable: Listenable.merge([player, animations]),
              builder: (context, _) {
                final current = player.current;
                final header = Padding(
                  padding: const EdgeInsets.fromLTRB(4, 4, 16, 0),
                  child: Row(
                    children: [
                      IconButton(
                        tooltip: 'Cerrar',
                        iconSize: 32,
                        color: Colors.white70,
                        icon: const Icon(Icons.keyboard_arrow_down_rounded),
                        onPressed: () => Navigator.of(context).pop(),
                      ),
                      const Expanded(
                        child: Text('Cola', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w600)),
                      ),
                    ],
                  ),
                );
                // En horizontal: lo que suena a la izquierda y lo que sigue a la derecha.
                if (current != null && context.isLandscape) {
                  return Row(
                    children: [
                      SizedBox(
                        width: context.sidePaneWidth,
                        child: NowPlayingPane(header: header, song: current),
                      ),
                      const Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            _UpNextHeader(),
                            Expanded(child: _UpNextList()),
                          ],
                        ),
                      ),
                    ],
                  );
                }
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    header,
                    if (current == null)
                      const Expanded(
                        child: Center(child: Text('Nada en reproducción', style: TextStyle(color: Colors.white70))),
                      )
                    else ...[
                      _NowPlaying(),
                      const _UpNextHeader(),
                      const Expanded(child: _UpNextList()),
                      const SeekBar(horizontalPadding: 24),
                      const TransportControls(),
                      const SizedBox(height: 4),
                    ],
                  ],
                );
              },
            ),
          ),
        ),
      ),
    );
  }
}

class _NowPlaying extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final song = player.current!;
    return Container(
      margin: const EdgeInsets.fromLTRB(16, 8, 16, 4),
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Row(
        children: [
          Artwork(path: song.path, size: 56, radius: 8),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('REPRODUCIENDO',
                    style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, letterSpacing: 0.6, color: Colors.white54)),
                const SizedBox(height: 2),
                Text(song.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600)),
                Text(song.artist,
                    maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: Colors.white60)),
              ],
            ),
          ),
          const SizedBox(width: 8),
          NowPlayingBars(playing: player.isPlaying, color: Colors.white, size: 18),
          const SizedBox(width: 6),
        ],
      ),
    );
  }
}

/// "A continuación", con aleatorio, repetir y borrar la cola.
/// Escucha al reproductor por su cuenta: se crea como `const` y su padre no lo reconstruye.
class _UpNextHeader extends StatelessWidget {
  const _UpNextHeader();

  @override
  Widget build(BuildContext context) => ListenableBuilder(listenable: player, builder: (context, _) => _header());

  Widget _header() {
    final upNext = player.upNext;
    final repeatIcon = player.loop == LoopMode.one ? Icons.repeat_one_rounded : Icons.repeat_rounded;
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 14, 12, 4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                // Si no hay lugar (horizontal, texto grande), se achica en vez de partir las palabras.
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: AlignmentDirectional.centerStart,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text('A continuación', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
                      if (upNext.isNotEmpty)
                        Text(countLabel(upNext.length), style: const TextStyle(fontSize: 13, color: Colors.white60)),
                    ],
                  ),
                ),
              ),
              _Pill(
                tooltip: player.shuffle ? 'Aleatorio: sí' : 'Aleatorio: no',
                icon: Icons.shuffle_rounded,
                active: player.shuffle,
                onTap: player.toggleShuffle,
              ),
              const SizedBox(width: 8),
              _Pill(
                tooltip: switch (player.loop) {
                  LoopMode.off => 'Repetir: no',
                  LoopMode.all => 'Repetir: todas',
                  LoopMode.one => 'Repetir: una',
                },
                icon: repeatIcon,
                active: player.loop != LoopMode.off,
                onTap: player.cycleLoop,
              ),
              if (upNext.isNotEmpty) ...[
                const SizedBox(width: 4),
                TextButton(
                  onPressed: player.clearUpNext,
                  style: TextButton.styleFrom(foregroundColor: Colors.white),
                  child: const Text('Borrar'),
                ),
              ],
            ],
          ),
          if (player.loop == LoopMode.all && upNext.isNotEmpty)
            const Padding(
              padding: EdgeInsets.only(top: 4),
              child: Text('Al terminar, la cola vuelve a empezar.',
                  style: TextStyle(color: Colors.white54, fontSize: 13)),
            ),
        ],
      ),
    );
  }
}

/// Botón redondeado de aleatorio o repetir: encendido, claro con el ícono oscuro.
class _Pill extends StatelessWidget {
  const _Pill({required this.tooltip, required this.icon, required this.active, required this.onTap});

  final String tooltip;
  final IconData icon;
  final bool active;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      toggled: active,
      child: IconButton(
        tooltip: tooltip,
        onPressed: onTap,
        style: IconButton.styleFrom(
          backgroundColor: active ? Colors.white.withValues(alpha: 0.9) : Colors.white.withValues(alpha: 0.12),
          foregroundColor: active ? const Color(0xff1c1c1e) : Colors.white,
          fixedSize: const Size(48, 34),
          minimumSize: const Size(48, 34),
          padding: EdgeInsets.zero,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
        ),
        iconSize: 20,
        icon: Icon(icon),
      ),
    );
  }
}

/// Las canciones que siguen. Como [_UpNextHeader], escucha al reproductor: al
/// quitar o mover una, la lista tiene que reconstruirse en el mismo cuadro.
class _UpNextList extends StatelessWidget {
  const _UpNextList();

  @override
  Widget build(BuildContext context) => ListenableBuilder(listenable: player, builder: (context, _) => _list());

  Widget _list() {
    final upNext = player.upNext;
    if (upNext.isEmpty) {
      return const Center(
        child: Padding(
          padding: EdgeInsets.symmetric(horizontal: 40),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.queue_music_rounded, size: 44, color: Colors.white38),
              SizedBox(height: 10),
              Text('No hay más canciones en la cola',
                  textAlign: TextAlign.center, style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600)),
              SizedBox(height: 4),
              Text(
                'Usa "Reproducir a continuación" o "Agregar a la cola" en cualquier canción.',
                textAlign: TextAlign.center,
                style: TextStyle(color: Colors.white60),
              ),
            ],
          ),
        ),
      );
    }
    return ReorderableListView.builder(
      buildDefaultDragHandles: false,
      padding: const EdgeInsets.only(top: 4, bottom: 12),
      itemCount: upNext.length,
      onReorderItem: player.moveUpNext,
      proxyDecorator: (child, index, animation) => Material(
        color: const Color(0xee2c2c2e),
        elevation: 6,
        borderRadius: BorderRadius.circular(10),
        child: child,
      ),
      itemBuilder: (context, i) {
        final entry = upNext[i];
        final song = entry.song;
        return Dismissible(
          key: ValueKey(entry.id),
          direction: DismissDirection.endToStart,
          background: const ColoredBox(
            color: Color(0xffff453a),
            child: Align(
              alignment: AlignmentDirectional.centerEnd,
              child: Padding(
                padding: EdgeInsetsDirectional.only(end: 24),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.delete_outline_rounded, color: Colors.white),
                    SizedBox(width: 8),
                    Text('Quitar', style: TextStyle(color: Colors.white, fontWeight: FontWeight.w600)),
                  ],
                ),
              ),
            ),
          ),
          onDismissed: (_) => player.removeEntry(entry),
          child: InkWell(
            onTap: () => player.skipToEntry(entry),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 6, 4, 6),
              child: Row(
                children: [
                  Artwork(path: song.path, size: 46, radius: 6),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(song.title, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 16)),
                        Text(
                          [song.artist, if (song.duration != null) formatDuration(song.duration!)].join(' · '),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontSize: 14, color: Colors.white60),
                        ),
                      ],
                    ),
                  ),
                  ReorderableDragStartListener(
                    index: i,
                    child: const Padding(
                      padding: EdgeInsets.fromLTRB(12, 10, 16, 10),
                      child: Icon(Icons.drag_handle_rounded, color: Colors.white38, semanticLabel: 'Mover'),
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}
