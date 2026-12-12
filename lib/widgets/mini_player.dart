import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../utils/theme_colors.dart';
import '../screens/player_screen.dart';
import '../services/animation_settings.dart';
import '../services/player_controller.dart';
import 'artwork.dart';

/// Barra inferior con la canción actual.
/// - Tocar o deslizar hacia arriba: abre el reproductor completo.
/// - Deslizar a la izquierda: siguiente canción; a la derecha: anterior.
class MiniPlayer extends StatefulWidget {
  const MiniPlayer({super.key});

  @override
  State<MiniPlayer> createState() => _MiniPlayerState();
}

class _MiniPlayerState extends State<MiniPlayer> with SingleTickerProviderStateMixin {
  /// Desplazamiento horizontal del contenido, en píxeles.
  late final AnimationController _dx = AnimationController.unbounded(vsync: this);
  double _width = 1;
  double _dy = 0;
  bool _switching = false;

  @override
  void dispose() {
    _dx.dispose();
    super.dispose();
  }

  void _open() => Navigator.of(context).push(PlayerScreen.route());

  bool _canGo(double direction) => direction < 0 ? player.hasNext : player.hasPrevious;

  void _onDragUpdate(DragUpdateDetails d) {
    if (_switching) return;
    final next = _dx.value + d.delta.dx;
    // Sin canción hacia ese lado: se mueve poco, como una goma.
    _dx.value = _canGo(next) ? next : _dx.value + d.delta.dx * 0.25;
  }

  Future<void> _onDragEnd(DragEndDetails d) async {
    if (_switching) return;
    final offset = _dx.value;
    final velocity = d.primaryVelocity ?? 0;
    final farEnough = offset.abs() > _width * 0.3;
    final fastEnough = velocity.abs() > 700 && velocity.sign == offset.sign;
    if (offset == 0 || !(farEnough || fastEnough) || !_canGo(offset)) {
      await _dx.animateTo(0,
          duration: animations.duration(AnimationKind.screens, const Duration(milliseconds: 300)),
          curve: Curves.easeOutBack);
      return;
    }

    _switching = true;
    final toLeft = offset < 0;
    HapticFeedback.selectionClick();
    // Sale hacia el lado del gesto, cambia de canción y la nueva entra por el otro.
    await _dx.animateTo(toLeft ? -_width : _width,
        duration: animations.duration(AnimationKind.screens, const Duration(milliseconds: 160)), curve: Curves.easeIn);
    toLeft ? player.skipToNext() : player.previousTrack();
    _dx.value = toLeft ? _width * 0.5 : -_width * 0.5;
    await _dx.animateTo(0,
        duration: animations.duration(AnimationKind.screens, const Duration(milliseconds: 260)),
        curve: Curves.easeOutCubic);
    _switching = false;
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: player,
      builder: (context, _) {
        final song = player.current;
        if (song == null) return const SizedBox.shrink();
        return GestureDetector(
          onHorizontalDragUpdate: _onDragUpdate,
          onHorizontalDragEnd: _onDragEnd,
          onVerticalDragStart: (_) => _dy = 0,
          onVerticalDragUpdate: (d) => _dy += d.delta.dy,
          onVerticalDragEnd: (d) {
            if ((d.primaryVelocity ?? 0) < -300 || _dy < -40) _open();
          },
          child: Material(
            color: Theme.of(context).colorScheme.surfaceContainer,
            child: InkWell(
              onTap: _open,
              child: SafeArea(
                top: false,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    _ProgressLine(),
                    LayoutBuilder(builder: (context, constraints) {
                      _width = constraints.maxWidth;
                      return ClipRect(
                        child: AnimatedBuilder(
                          animation: _dx,
                          builder: (context, child) => Transform.translate(
                            offset: Offset(_dx.value, 0),
                            child: Opacity(
                              opacity: (1 - _dx.value.abs() / _width * 0.8).clamp(0.0, 1.0),
                              child: child,
                            ),
                          ),
                          child: Padding(
                            padding: const EdgeInsets.fromLTRB(12, 8, 4, 8),
                            child: Row(
                              children: [
                                Hero(tag: 'artwork', child: Artwork(path: song.path, size: 44)),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Text(song.title,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: const TextStyle(fontWeight: FontWeight.w600)),
                                      Text(song.artist,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: TextStyle(color: context.textMuted, fontSize: 13)),
                                    ],
                                  ),
                                ),
                                IconButton(
                                  iconSize: 34,
                                  tooltip: player.isPlaying ? 'Pausar' : 'Reproducir',
                                  icon: Icon(player.isPlaying ? Icons.pause_rounded : Icons.play_arrow_rounded),
                                  onPressed: player.togglePlay,
                                ),
                                IconButton(
                                  iconSize: 30,
                                  tooltip: 'Siguiente',
                                  icon: const Icon(Icons.skip_next_rounded),
                                  onPressed: player.hasNext ? player.skipToNext : null,
                                ),
                              ],
                            ),
                          ),
                        ),
                      );
                    }),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

class _ProgressLine extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<Duration>(
      valueListenable: player.position,
      builder: (context, pos, _) {
        final total = player.duration.value.inMilliseconds;
        final value = total <= 0 ? 0.0 : (pos.inMilliseconds / total).clamp(0.0, 1.0);
        return LinearProgressIndicator(
          value: value,
          minHeight: 2,
          backgroundColor: context.overlay,
        );
      },
    );
  }
}
