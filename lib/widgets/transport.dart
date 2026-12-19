import 'package:flutter/material.dart';

import '../services/animation_settings.dart';
import '../services/player_controller.dart';
import '../utils/format.dart';
import 'pressable.dart';

/// Barra de progreso: fina y sin botón visible; se engrosa al arrastrarla.
/// Debajo, el tiempo transcurrido y el que falta.
class SeekBar extends StatefulWidget {
  const SeekBar({super.key, this.color = Colors.white, this.horizontalPadding = 28});

  final Color color;
  final double horizontalPadding;

  @override
  State<SeekBar> createState() => _SeekBarState();
}

class _SeekBarState extends State<SeekBar> {
  double? _dragValue; // Mientras se arrastra, no se sigue la posición real.

  @override
  Widget build(BuildContext context) {
    final dragging = _dragValue != null;
    final color = widget.color;
    return ValueListenableBuilder<Duration>(
      valueListenable: player.duration,
      builder: (context, total, _) => ValueListenableBuilder<Duration>(
        valueListenable: player.position,
        builder: (context, pos, _) {
          final max = total.inMilliseconds.toDouble();
          final value = (_dragValue ?? pos.inMilliseconds.toDouble()).clamp(0.0, max <= 0 ? 0.0 : max);
          final shown = Duration(milliseconds: value.round());
          return Padding(
            padding: EdgeInsets.symmetric(horizontal: widget.horizontalPadding),
            child: Column(
              children: [
                TweenAnimationBuilder<double>(
                  tween: Tween(end: dragging ? 1 : 0),
                  duration: animations.duration(AnimationKind.controls, const Duration(milliseconds: 180)),
                  curve: Curves.easeOut,
                  builder: (context, t, slider) => SliderTheme(
                    data: SliderTheme.of(context).copyWith(
                      trackHeight: 6 + 5 * t,
                      activeTrackColor: color.withValues(alpha: 0.85 + 0.15 * t),
                      inactiveTrackColor: color.withValues(alpha: 0.22),
                      disabledActiveTrackColor: color.withValues(alpha: 0.22),
                      disabledInactiveTrackColor: color.withValues(alpha: 0.22),
                      thumbShape: SliderComponentShape.noThumb,
                      overlayShape: SliderComponentShape.noOverlay,
                      trackShape: const _FlatTrackShape(),
                      showValueIndicator: ShowValueIndicator.never,
                      padding: EdgeInsets.zero,
                    ),
                    child: slider!,
                  ),
                  child: SizedBox(
                    height: 28,
                    child: Slider(
                      min: 0,
                      max: max <= 0 ? 1 : max,
                      value: max <= 0 ? 0 : value,
                      semanticFormatterCallback: (v) => formatDuration(Duration(milliseconds: v.round())),
                      onChanged: max <= 0 ? null : (v) => setState(() => _dragValue = v),
                      onChangeEnd: (v) {
                        player.seek(Duration(milliseconds: v.round()));
                        setState(() => _dragValue = null);
                      },
                    ),
                  ),
                ),
                DefaultTextStyle.merge(
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: color.withValues(alpha: dragging ? 1 : 0.55),
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(formatDuration(shown)),
                      Text('-${formatDuration(total - shown)}'),
                    ],
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}

/// Pista sin el engrosamiento de la parte recorrida.
class _FlatTrackShape extends RoundedRectSliderTrackShape {
  const _FlatTrackShape();

  @override
  void paint(
    PaintingContext context,
    Offset offset, {
    required RenderBox parentBox,
    required SliderThemeData sliderTheme,
    required Animation<double> enableAnimation,
    required TextDirection textDirection,
    required Offset thumbCenter,
    Offset? secondaryOffset,
    bool isDiscrete = false,
    bool isEnabled = false,
    double additionalActiveTrackHeight = 2,
  }) {
    super.paint(
      context,
      offset,
      parentBox: parentBox,
      sliderTheme: sliderTheme,
      enableAnimation: enableAnimation,
      textDirection: textDirection,
      thumbCenter: thumbCenter,
      secondaryOffset: secondaryOffset,
      isDiscrete: isDiscrete,
      isEnabled: isEnabled,
      additionalActiveTrackHeight: 0,
    );
  }
}

/// Ícono de reproducir/pausar que se transforma de uno a otro.
class PlayPauseIcon extends StatefulWidget {
  const PlayPauseIcon({super.key, required this.playing, this.size = 40, this.color});

  final bool playing;
  final double size;
  final Color? color;

  @override
  State<PlayPauseIcon> createState() => _PlayPauseIconState();
}

class _PlayPauseIconState extends State<PlayPauseIcon> with SingleTickerProviderStateMixin {
  late final AnimationController _icon = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 250),
    value: widget.playing ? 1 : 0,
  );

  @override
  void didUpdateWidget(PlayPauseIcon old) {
    super.didUpdateWidget(old);
    if (old.playing == widget.playing) return;
    if (!animations.allows(AnimationKind.controls)) {
      _icon.value = widget.playing ? 1 : 0; // Sin animación: cambia de golpe.
    } else {
      widget.playing ? _icon.forward() : _icon.reverse();
    }
  }

  @override
  void dispose() {
    _icon.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) =>
      AnimatedIcon(icon: AnimatedIcons.play_pause, progress: _icon, size: widget.size, color: widget.color);
}

/// Anterior, reproducir/pausar y siguiente, en tamaño compacto
/// (pantallas de letra y cola).
class TransportControls extends StatelessWidget {
  const TransportControls({super.key, this.color = Colors.white});

  final Color color;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: player,
      builder: (context, _) => Row(
        mainAxisAlignment: MainAxisAlignment.spaceEvenly,
        children: [
          PressScale(
            child: IconButton(
              tooltip: 'Anterior',
              iconSize: 36,
              color: color,
              icon: const Icon(Icons.fast_rewind_rounded),
              onPressed: player.skipToPrevious,
            ),
          ),
          PressScale(
            child: IconButton(
              tooltip: player.isPlaying ? 'Pausar' : 'Reproducir',
              iconSize: 44,
              color: color,
              icon: PlayPauseIcon(playing: player.isPlaying, size: 44, color: color),
              onPressed: player.togglePlay,
            ),
          ),
          PressScale(
            child: IconButton(
              tooltip: 'Siguiente',
              iconSize: 36,
              color: color,
              disabledColor: color.withValues(alpha: 0.3),
              icon: const Icon(Icons.fast_forward_rounded),
              onPressed: player.hasNext ? player.skipToNext : null,
            ),
          ),
        ],
      ),
    );
  }
}
