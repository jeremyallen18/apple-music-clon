import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/material.dart';

/// Texto que se ilumina de izquierda a derecha mientras suena, como en un
/// karaoke. Si la línea ocupa varios renglones, se llenan uno tras otro.
///
/// La posición del reproductor llega unas pocas veces por segundo; entre una
/// y otra se calcula cuadro a cuadro para que el relleno avance suave.
class KaraokeText extends StatefulWidget {
  const KaraokeText({
    super.key,
    required this.text,
    required this.style,
    required this.start,
    required this.end,
    required this.position,
    required this.isPlaying,
    this.idleColor = Colors.white38,
    this.activeColor = Colors.white,
    this.animate = true,
    this.maxLines,
  });

  final String text;

  /// Estilo base; el color se toma de [idleColor] y [activeColor].
  final TextStyle style;

  /// Momento en que empieza la línea y en que empieza la siguiente (null si es la última).
  final Duration start;
  final Duration? end;

  final ValueListenable<Duration> position;
  final bool Function() isPlaying;

  final Color idleColor;
  final Color activeColor;

  /// Sin animación la línea se muestra completa iluminada.
  final bool animate;
  final int? maxLines;

  /// Cuánto tarda en llenarse: lo que dura la línea, pero sin estirarse en los
  /// silencios largos (se estima por la cantidad de letras).
  static Duration fillDuration(String text, Duration start, Duration? end) {
    final estimate = Duration(milliseconds: 700 + text.length * 85);
    if (end == null) return estimate;
    final gap = end - start;
    if (gap <= Duration.zero) return const Duration(milliseconds: 1);
    // Deja un respiro al final para que se lea completa antes de cambiar.
    final usable = Duration(milliseconds: (gap.inMilliseconds * 0.92).round());
    return usable < estimate ? usable : estimate;
  }

  /// Avance de 0 a 1 en [position].
  static double progressAt(String text, Duration start, Duration? end, Duration position) {
    final total = fillDuration(text, start, end).inMicroseconds;
    final done = (position - start).inMicroseconds;
    return (done / total).clamp(0.0, 1.0);
  }

  @override
  State<KaraokeText> createState() => _KaraokeTextState();
}

class _KaraokeTextState extends State<KaraokeText> with SingleTickerProviderStateMixin {
  late final Ticker _ticker = createTicker(_onTick);
  final _progress = ValueNotifier<double>(0);
  Duration _lastPosition = Duration.zero;
  // Tiempo del ticker en el último cuadro y cuando llegó la última posición.
  Duration _lastTick = Duration.zero;
  Duration _base = Duration.zero;

  @override
  void initState() {
    super.initState();
    widget.position.addListener(_onPosition);
    _onPosition();
  }

  @override
  void didUpdateWidget(KaraokeText old) {
    super.didUpdateWidget(old);
    if (old.position != widget.position) {
      old.position.removeListener(_onPosition);
      widget.position.addListener(_onPosition);
    }
    _onPosition();
  }

  @override
  void dispose() {
    widget.position.removeListener(_onPosition);
    _ticker.dispose();
    _progress.dispose();
    super.dispose();
  }

  void _onPosition() {
    _lastPosition = widget.position.value;
    _base = _lastTick;
    _update(_lastPosition);
  }

  void _onTick(Duration elapsed) {
    _lastTick = elapsed;
    final playing = widget.isPlaying();
    final estimated = playing ? _lastPosition + (elapsed - _base) : _lastPosition;
    // Nunca más de un segundo por delante de lo último que dijo el reproductor:
    // si deja de avisar, se espera quieto (sin gastar cuadros) a la próxima posición.
    final stalled = estimated - _lastPosition > const Duration(seconds: 1);
    _update(stalled ? _lastPosition + const Duration(seconds: 1) : estimated);
    if ((!playing || stalled) && _ticker.isActive) _ticker.stop();
  }

  void _update(Duration position) {
    if (!widget.animate) {
      _progress.value = 1;
      if (_ticker.isActive) _ticker.stop();
      return;
    }
    final p = KaraokeText.progressAt(widget.text, widget.start, widget.end, position);
    _progress.value = p;
    final needsTicks = p < 1 && position >= widget.start - const Duration(milliseconds: 300);
    if (needsTicks && !_ticker.isActive && widget.isPlaying()) {
      _lastTick = _base = Duration.zero;
      _ticker.start();
    } else if (!needsTicks && _ticker.isActive) {
      _ticker.stop();
    }
  }

  @override
  Widget build(BuildContext context) {
    final direction = Directionality.of(context);
    final scaler = MediaQuery.textScalerOf(context);
    // Como Text: hereda la fuente y el estilo del tema, y encima van los de [style].
    final style = DefaultTextStyle.of(context).style.merge(widget.style);
    return LayoutBuilder(builder: (context, constraints) {
      TextPainter painter(Color color) => TextPainter(
            text: TextSpan(text: widget.text, style: style.copyWith(color: color)),
            textDirection: direction,
            textScaler: scaler,
            maxLines: widget.maxLines,
            ellipsis: widget.maxLines == null ? null : '…',
          )..layout(maxWidth: constraints.maxWidth.isFinite ? constraints.maxWidth : double.infinity);
      final idle = painter(widget.idleColor);
      final active = painter(widget.activeColor);
      return Semantics(
        label: widget.text,
        child: ExcludeSemantics(
          child: RepaintBoundary(
            child: CustomPaint(
              size: idle.size,
              painter: _KaraokePainter(idle, active, _progress),
            ),
          ),
        ),
      );
    });
  }
}

class _KaraokePainter extends CustomPainter {
  _KaraokePainter(this.idle, this.active, this.progress) : super(repaint: progress);

  final TextPainter idle;
  final TextPainter active;
  final ValueListenable<double> progress;

  /// Ancho del borde difuminado entre lo cantado y lo que falta.
  static const _feather = 14.0;

  @override
  void paint(Canvas canvas, Size size) {
    final p = progress.value;
    if (p < 1) idle.paint(canvas, Offset.zero);
    if (p <= 0) return;
    if (p >= 1) {
      active.paint(canvas, Offset.zero);
      return;
    }

    final lines = active.computeLineMetrics();
    final total = lines.fold<double>(0, (sum, l) => sum + l.width);
    var remaining = total * p;
    for (final line in lines) {
      if (remaining <= 0) break;
      final take = math.min(remaining, line.width);
      remaining -= take;
      final top = line.baseline - line.ascent;
      final bottom = line.baseline + line.descent;
      final edge = line.left + take;
      final rect = Rect.fromLTRB(line.left, top, math.min(edge + _feather / 2, line.left + line.width + _feather), bottom);

      // El renglón ya cantado se pinta completo; el que está en curso termina
      // con un degradado para que el avance no se vea a saltos.
      canvas.saveLayer(rect, Paint());
      canvas.clipRect(rect);
      active.paint(canvas, Offset.zero);
      if (take < line.width) {
        final fadeStart = math.max(line.left, edge - _feather / 2);
        canvas.drawRect(
          rect,
          Paint()
            ..blendMode = BlendMode.dstIn
            ..shader = const LinearGradient(
              colors: [Colors.white, Colors.transparent],
              stops: [0, 1],
            ).createShader(Rect.fromLTRB(fadeStart, top, math.max(edge + _feather / 2, fadeStart + 1), bottom)),
        );
      }
      canvas.restore();
    }
  }

  @override
  bool shouldRepaint(_KaraokePainter old) => old.idle != idle || old.active != active || old.progress != progress;
}
