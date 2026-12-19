import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../screens/player_screen.dart';
import '../services/animation_settings.dart';
import '../services/player_controller.dart';
import '../utils/theme_colors.dart';
import 'artwork.dart';
import 'frosted_bar.dart';
import 'pressable.dart';

/// Tarjeta con la canción actual, sobre la barra de navegación o al pie de las pantallas.
/// - Tocar o deslizar hacia arriba: abre el reproductor completo.
/// - Deslizar a la izquierda: siguiente canción; a la derecha: anterior.
class MiniPlayer extends StatefulWidget {
  const MiniPlayer({super.key, this.standalone = false});

  /// Sola al pie de una pantalla: lleva su propio fondo translúcido y deja
  /// el espacio de la barra del sistema. Si no, va dentro de la barra inferior.
  final bool standalone;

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
        // En pantallas anchas (horizontal, tabletas) la tarjeta no se estira de lado a lado.
        final card = Center(
          heightFactor: 1,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 640),
            child: _card(context, song.path, song.title, song.artist),
          ),
        );
        if (!widget.standalone) return Padding(padding: const EdgeInsets.fromLTRB(8, 8, 8, 0), child: card);
        // El SafeArea también deja libres los costados (cámara y barra del sistema en horizontal).
        return FrostedBar(
          child: SafeArea(
            top: false,
            child: Padding(padding: const EdgeInsets.all(8), child: card),
          ),
        );
      },
    );
  }

  Widget _card(BuildContext context, String path, String title, String artist) {
    final dark = context.isDark;
    return GestureDetector(
      onHorizontalDragUpdate: _onDragUpdate,
      onHorizontalDragEnd: _onDragEnd,
      onVerticalDragStart: (_) => _dy = 0,
      onVerticalDragUpdate: (d) => _dy += d.delta.dy,
      onVerticalDragEnd: (d) {
        if ((d.primaryVelocity ?? 0) < -300 || _dy < -40) _open();
      },
      child: Semantics(
        button: true,
        label: 'Reproduciendo: $title, de $artist. Abrir el reproductor',
        excludeSemantics: false,
        child: Material(
          color: dark ? const Color(0xff2a2a2d) : Colors.white,
          elevation: dark ? 0 : 3,
          shadowColor: Colors.black26,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
            side: dark ? BorderSide(color: Colors.white.withValues(alpha: 0.06), width: 0.5) : BorderSide.none,
          ),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: _open,
            child: Stack(
              children: [
                LayoutBuilder(builder: (context, constraints) {
                  _width = constraints.maxWidth;
                  return AnimatedBuilder(
                    animation: _dx,
                    builder: (context, child) => Transform.translate(
                      offset: Offset(_dx.value, 0),
                      child: Opacity(
                        opacity: (1 - _dx.value.abs() / _width * 0.8).clamp(0.0, 1.0),
                        child: child,
                      ),
                    ),
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(8, 8, 4, 8),
                      child: Row(
                        children: [
                          Hero(tag: 'artwork', child: Artwork(path: path, size: 44, radius: 8)),
                          const SizedBox(width: 12),
                          Expanded(
                            child: ExcludeSemantics(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Text(title,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600, height: 1.25)),
                                  Text(artist,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(fontSize: 13, height: 1.3, color: context.textMuted)),
                                ],
                              ),
                            ),
                          ),
                          PressScale(
                            child: IconButton(
                              iconSize: 32,
                              tooltip: player.isPlaying ? 'Pausar' : 'Reproducir',
                              color: Theme.of(context).colorScheme.onSurface,
                              icon: AnimatedSwitcher(
                                duration:
                                    animations.duration(AnimationKind.controls, const Duration(milliseconds: 180)),
                                transitionBuilder: (child, a) => ScaleTransition(
                                  scale: Tween(begin: 0.6, end: 1.0).animate(a),
                                  child: FadeTransition(opacity: a, child: child),
                                ),
                                child: Icon(
                                  player.isPlaying ? Icons.pause_rounded : Icons.play_arrow_rounded,
                                  key: ValueKey(player.isPlaying),
                                ),
                              ),
                              onPressed: player.togglePlay,
                            ),
                          ),
                          PressScale(
                            child: IconButton(
                              iconSize: 28,
                              tooltip: 'Siguiente',
                              color: Theme.of(context).colorScheme.onSurface,
                              icon: const Icon(Icons.fast_forward_rounded),
                              onPressed: player.hasNext ? player.skipToNext : null,
                            ),
                          ),
                        ],
                      ),
                    ),
                  );
                }),
                const Positioned(left: 0, right: 0, bottom: 0, child: _ProgressLine()),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _ProgressLine extends StatelessWidget {
  const _ProgressLine();

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<Duration>(
      valueListenable: player.position,
      builder: (context, pos, _) {
        final total = player.duration.value.inMilliseconds;
        final value = total <= 0 ? 0.0 : (pos.inMilliseconds / total).clamp(0.0, 1.0);
        return Align(
          alignment: AlignmentDirectional.centerStart,
          child: FractionallySizedBox(
            widthFactor: value,
            child: Container(height: 2, color: context.accent),
          ),
        );
      },
    );
  }
}
