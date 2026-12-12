import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';

import 'animation_settings.dart';
import 'library_service.dart';

/// Color de fondo cuando la canción no tiene portada.
const kDefaultPlayerColor = Color(0xff5a1a20);

/// Color de abajo del degradado, el mismo del resto de la app.
const kBackgroundBottom = Color(0xff141416);

/// Colores de una portada listos para el fondo: uno principal y varios para las manchas animadas.
class ArtworkPalette {
  const ArtworkPalette(this.background, this.blobs);

  /// Sin portada: el color por defecto con dos variaciones.
  static final fallback = ArtworkPalette(kDefaultPlayerColor, paletteVariations(const Color(0xffa02a36)));

  final Color background;
  final List<Color> blobs;
}

/// Colores principales de las portadas, calculados sin paquetes externos.
class ArtworkColors {
  ArtworkColors._();

  static final _cache = <String, Future<ArtworkPalette?>>{};

  /// Color de fondo para la canción en [path], o null si no tiene portada.
  static Future<Color?> forSong(String path) async => (await paletteForSong(path))?.background;

  /// Colores para el fondo animado de [path], o null si no tiene portada.
  static Future<ArtworkPalette?> paletteForSong(String path) {
    final cached = _cache.remove(path);
    if (cached != null) return _cache[path] = cached; // Mueve al final (LRU).
    if (_cache.length >= 60) _cache.remove(_cache.keys.first);
    return _cache[path] = _compute(path);
  }

  /// Olvida los colores de [path] (su portada cambió).
  static void forget(String path) => _cache.remove(path);

  /// Olvida todos los colores calculados (poca memoria).
  static void clear() => _cache.clear();

  static Future<ArtworkPalette?> _compute(String path) async {
    try {
      final bytes = await LibraryService.artwork(path);
      if (bytes == null) return null;
      // 32x32 basta para el color y es muy rápido de decodificar.
      final codec = await ui.instantiateImageCodec(bytes, targetWidth: 32, targetHeight: 32);
      final frame = await codec.getNextFrame();
      final data = await frame.image.toByteData(format: ui.ImageByteFormat.rawRgba);
      frame.image.dispose();
      codec.dispose();
      if (data == null) return null;
      final rgba = data.buffer.asUint8List();
      final dominant = pickDominantColor(rgba);
      if (dominant == null) return null;
      return ArtworkPalette(backgroundFor(dominant), [for (final c in pickPalette(rgba)) blobColorFor(c)]);
    } catch (_) {
      return null;
    }
  }
}

/// Píxeles agrupados por tono. Ver [pickDominantColor].
class _HueBuckets {
  _HueBuckets(Uint8List rgba) {
    for (var i = 0; i + 3 < rgba.length; i += 4) {
      if (rgba[i + 3] < 128) continue; // Transparente.
      final r = rgba[i], g = rgba[i + 1], b = rgba[i + 2];
      allR += r;
      allG += g;
      allB += b;
      count++;

      final hsl = HSLColor.fromColor(Color.fromARGB(255, r, g, b));
      // Ni casi negro, ni casi blanco, ni casi gris: no aportan "color".
      if (hsl.lightness < 0.1 || hsl.lightness > 0.92 || hsl.saturation < 0.18) continue;
      final bucket = (hsl.hue / 360 * buckets).floor() % buckets;
      final w = hsl.saturation * (1 - (hsl.lightness - 0.5).abs());
      weight[bucket] += w;
      sums[bucket][0] += r * w;
      sums[bucket][1] += g * w;
      sums[bucket][2] += b * w;
    }
  }

  static const buckets = 12;
  final weight = List<double>.filled(buckets, 0);
  final sums = List.generate(buckets, (_) => [0.0, 0.0, 0.0]);
  var allR = 0.0, allG = 0.0, allB = 0.0;
  var count = 0;

  Color colorOf(int bucket) {
    final w = weight[bucket];
    return Color.fromARGB(
        255, (sums[bucket][0] / w).round(), (sums[bucket][1] / w).round(), (sums[bucket][2] / w).round());
  }

  Color get average => Color.fromARGB(255, (allR / count).round(), (allG / count).round(), (allB / count).round());

  /// Grupos ordenados de más a menos color.
  List<int> get ranked => List.generate(buckets, (i) => i)..sort((a, b) => weight[b].compareTo(weight[a]));
}

/// Elige el color dominante de píxeles RGBA: agrupa por tono los píxeles con
/// color, pesando por saturación, y promedia el grupo más fuerte. Si la imagen
/// es casi gris, devuelve el promedio general.
Color? pickDominantColor(Uint8List rgba) {
  final b = _HueBuckets(rgba);
  if (b.count == 0) return null;
  final best = b.ranked.first;
  // Necesita un mínimo de color para no teñir una portada en blanco y negro.
  return b.weight[best] > b.count * 0.04 ? b.colorOf(best) : b.average;
}

/// Hasta [max] colores distintos de la portada, el dominante primero.
/// Si tiene pocos colores, se completa con variaciones del principal.
List<Color> pickPalette(Uint8List rgba, {int max = 4}) {
  final b = _HueBuckets(rgba);
  if (b.count == 0) return const [];
  final colors = [
    for (final i in b.ranked)
      if (b.weight[i] > b.count * 0.03) b.colorOf(i),
  ].take(max).toList();
  if (colors.isEmpty) colors.add(b.average);
  if (colors.length < 3) {
    for (final v in paletteVariations(colors.first)) {
      if (colors.length >= 3) break;
      colors.add(v);
    }
  }
  return colors;
}

/// Dos variaciones de [c] (tono corrido, más claro y más oscuro) para portadas de un solo color.
List<Color> paletteVariations(Color c) {
  final hsl = HSLColor.fromColor(c);
  return [
    hsl.withHue((hsl.hue + 28) % 360).withLightness((hsl.lightness + 0.12).clamp(0.0, 1.0)).toColor(),
    hsl.withHue((hsl.hue + 332) % 360).withLightness((hsl.lightness - 0.1).clamp(0.0, 1.0)).toColor(),
  ];
}

/// Ajusta un color para usarlo de fondo bajo texto blanco: lo oscurece y le
/// baja un poco la saturación para que no grite.
Color backgroundFor(Color color) {
  final hsl = HSLColor.fromColor(color);
  return hsl.withLightness(hsl.lightness.clamp(0.16, 0.34)).withSaturation(hsl.saturation.clamp(0.0, 0.7)).toColor();
}

/// Como [backgroundFor] pero algo más vivo: las manchas se mezclan con el fondo oscuro.
Color blobColorFor(Color color) {
  final hsl = HSLColor.fromColor(color);
  return hsl.withLightness(hsl.lightness.clamp(0.22, 0.45)).withSaturation(hsl.saturation.clamp(0.0, 0.8)).toColor();
}

/// Fondo con los colores de la portada de [path]. Mientras calcula los
/// colores de una canción nueva conserva los anteriores, y luego cambia suave.
/// Con el fondo animado activo, manchas de color se mueven despacio;
/// [moving] en false (en pausa) las hace ir más lento.
class ArtworkBackground extends StatefulWidget {
  const ArtworkBackground({super.key, required this.path, required this.child, this.moving = true});

  final String? path;
  final Widget child;
  final bool moving;

  @override
  State<ArtworkBackground> createState() => _ArtworkBackgroundState();
}

class _ArtworkBackgroundState extends State<ArtworkBackground> with TickerProviderStateMixin {
  ArtworkPalette _from = ArtworkPalette.fallback;
  ArtworkPalette _to = ArtworkPalette.fallback;
  late final AnimationController _mix = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 900),
    value: 1,
  );
  late final StreamSubscription<String> _changes;

  // Tiempo propio de las manchas: avanza más lento en pausa.
  late final Ticker _ticker = createTicker(_tick);
  final _time = ValueNotifier<double>(0);
  Duration _last = Duration.zero;
  double _speed = 1;

  @override
  void initState() {
    super.initState();
    _resolve();
    _changes = LibraryService.artworkChanges.listen((path) {
      if (path == widget.path) _resolve();
    });
    animations.addListener(_syncTicker);
    _syncTicker();
  }

  @override
  void dispose() {
    animations.removeListener(_syncTicker);
    _changes.cancel();
    _ticker.dispose();
    _mix.dispose();
    _time.dispose();
    super.dispose();
  }

  @override
  void didUpdateWidget(ArtworkBackground old) {
    super.didUpdateWidget(old);
    if (old.path != widget.path) _resolve();
  }

  void _syncTicker() {
    final animate = animations.allows(AnimationKind.background);
    if (animate && !_ticker.isActive) {
      _last = Duration.zero;
      _ticker.start();
    } else if (!animate && _ticker.isActive) {
      _ticker.stop();
    }
    if (mounted) setState(() {});
  }

  void _tick(Duration elapsed) {
    final dt = (elapsed - _last).inMicroseconds / 1e6;
    _last = elapsed;
    // La velocidad se acerca suave a la de destino: no frena de golpe al pausar.
    final target = widget.moving ? 1.0 : 0.25;
    _speed += (target - _speed) * math.min(1, dt * 2);
    _time.value += dt * _speed;
  }

  Future<void> _resolve() async {
    final path = widget.path;
    final palette = path == null ? null : await ArtworkColors.paletteForSong(path);
    // Ignora resultados de una canción que ya no es la actual.
    if (!mounted || path != widget.path) return;
    final next = palette ?? ArtworkPalette.fallback;
    setState(() {
      _from = _current;
      _to = next;
    });
    _mix.duration = animations.duration(AnimationKind.background, const Duration(milliseconds: 900));
    if (_mix.duration == Duration.zero) {
      _mix.value = 1;
    } else {
      _mix.forward(from: 0);
    }
  }

  /// Colores en este momento de la transición entre [_from] y [_to].
  ArtworkPalette get _current {
    final t = Curves.easeOut.transform(_mix.value);
    final n = math.max(_from.blobs.length, _to.blobs.length);
    Color at(List<Color> list, int i) => list[i % list.length];
    return ArtworkPalette(
      Color.lerp(_from.background, _to.background, t)!,
      [for (var i = 0; i < n; i++) Color.lerp(at(_from.blobs, i), at(_to.blobs, i), t)!],
    );
  }

  @override
  Widget build(BuildContext context) {
    final animated = animations.allows(AnimationKind.background);
    // Las manchas se repintan en cada frame: el contenido va en su propia capa
    // para que no se vuelva a dibujar (textos, botones, portada) cada vez.
    final content = RepaintBoundary(child: widget.child);
    return RepaintBoundary(
      child: AnimatedBuilder(
        animation: _mix,
        builder: (context, child) {
          final palette = _current;
          return DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [palette.background, kBackgroundBottom],
                stops: const [0.0, 0.85],
              ),
            ),
            child: animated
                ? CustomPaint(
                    painter: BlobsPainter(palette.blobs, _time),
                    isComplex: true,
                    willChange: true,
                    child: child,
                  )
                : child,
          );
        },
        child: content,
      ),
    );
  }
}

/// Manchas grandes y difusas que flotan siguiendo curvas de Lissajous.
/// Abajo se oscurece para que los controles se lean bien.
class BlobsPainter extends CustomPainter {
  BlobsPainter(this.colors, this.time) : super(repaint: time);

  final List<Color> colors;
  final ValueListenable<double> time;

  // Cada mancha: centro, amplitud y velocidades distintas para que nunca se repita igual.
  static const _paths = [
    (cx: 0.25, cy: 0.18, ax: 0.30, ay: 0.16, fx: 0.21, fy: 0.17, r: 0.75),
    (cx: 0.80, cy: 0.30, ax: 0.25, ay: 0.20, fx: 0.15, fy: 0.23, r: 0.70),
    (cx: 0.40, cy: 0.55, ax: 0.35, ay: 0.18, fx: 0.18, fy: 0.13, r: 0.80),
    (cx: 0.70, cy: 0.75, ax: 0.30, ay: 0.15, fx: 0.12, fy: 0.19, r: 0.65),
  ];

  @override
  void paint(Canvas canvas, Size size) {
    if (colors.isEmpty) return;
    final t = time.value;
    final side = math.max(size.width, size.height);
    for (var i = 0; i < _paths.length; i++) {
      final p = _paths[i];
      final phase = i * 1.7;
      final center = Offset(
        size.width * (p.cx + p.ax * math.sin(t * p.fx + phase)),
        size.height * (p.cy + p.ay * math.cos(t * p.fy + phase * 0.6)),
      );
      final radius = side * p.r * 0.6 * (1 + 0.12 * math.sin(t * 0.3 + phase));
      final color = colors[i % colors.length];
      final paint = Paint()
        ..shader = ui.Gradient.radial(
          center,
          radius,
          [color.withValues(alpha: 0.75), color.withValues(alpha: 0.25), color.withValues(alpha: 0)],
          const [0.0, 0.5, 1.0],
        );
      canvas.drawCircle(center, radius, paint);
    }
    // Velo oscuro de abajo: el texto y los botones blancos siempre se leen.
    final rect = Offset.zero & size;
    canvas.drawRect(
      rect,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0x00141416), Color(0x66141416), Color(0xee141416)],
          stops: [0.0, 0.55, 1.0],
        ).createShader(rect),
    );
  }

  @override
  bool shouldRepaint(BlobsPainter old) => old.colors != colors;
}
