import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../services/animation_settings.dart';

/// Barras de ecualizador que marcan la canción que suena.
/// Se mueven mientras suena; en pausa (o sin animaciones) quedan quietas.
class NowPlayingBars extends StatefulWidget {
  const NowPlayingBars({super.key, required this.playing, required this.color, this.size = 16});

  final bool playing;
  final Color color;
  final double size;

  @override
  State<NowPlayingBars> createState() => _NowPlayingBarsState();
}

class _NowPlayingBarsState extends State<NowPlayingBars> with SingleTickerProviderStateMixin {
  late final AnimationController _t = AnimationController(vsync: this, duration: const Duration(milliseconds: 2400));

  bool get _animate => widget.playing && animations.allows(AnimationKind.controls);

  @override
  void initState() {
    super.initState();
    if (_animate) _t.repeat();
  }

  @override
  void didUpdateWidget(NowPlayingBars old) {
    super.didUpdateWidget(old);
    if (_animate && !_t.isAnimating) {
      _t.repeat();
    } else if (!_animate && _t.isAnimating) {
      _t.stop();
    }
  }

  @override
  void dispose() {
    _t.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: widget.playing ? 'Sonando' : 'En pausa',
      child: RepaintBoundary(
        child: CustomPaint(
          size: Size.square(widget.size),
          painter: _BarsPainter(_t, widget.color, moving: _animate),
        ),
      ),
    );
  }
}

class _BarsPainter extends CustomPainter {
  _BarsPainter(this.t, this.color, {required this.moving}) : super(repaint: t);

  final Animation<double> t;
  final Color color;
  final bool moving;

  /// Alturas en reposo (0 a 1) y velocidades de cada barra.
  static const _rest = [0.55, 0.9, 0.4, 0.7];
  static const _speed = [3.0, 2.0, 4.0, 5.0];
  static const _phase = [0.0, 1.3, 2.1, 0.7];

  @override
  void paint(Canvas canvas, Size size) {
    const count = 4;
    final gap = size.width * 0.12;
    final barWidth = (size.width - gap * (count - 1)) / count;
    final paint = Paint()..color = color;
    for (var i = 0; i < count; i++) {
      final double level;
      if (moving) {
        final a = t.value * 2 * math.pi * _speed[i] + _phase[i];
        level = 0.25 + 0.75 * (0.5 + 0.5 * math.sin(a)) * (0.7 + 0.3 * math.sin(a * 0.37 + i));
      } else {
        level = _rest[i] * 0.6;
      }
      final h = math.max(barWidth, size.height * level.clamp(0.0, 1.0));
      final rect = Rect.fromLTWH(i * (barWidth + gap), size.height - h, barWidth, h);
      canvas.drawRRect(RRect.fromRectAndRadius(rect, Radius.circular(barWidth / 2)), paint);
    }
  }

  @override
  bool shouldRepaint(_BarsPainter old) => old.color != color || old.moving != moving || old.t != t;
}
