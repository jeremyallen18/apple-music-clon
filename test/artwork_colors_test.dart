import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:musicplayer/services/artwork_colors.dart';

/// Imagen RGBA de [n] píxeles: [counts] indica cuántos de cada color.
Uint8List image(Map<Color, int> counts, {int alpha = 255}) {
  final out = <int>[];
  counts.forEach((c, n) {
    for (var i = 0; i < n; i++) {
      out.addAll([(c.r * 255).round(), (c.g * 255).round(), (c.b * 255).round(), alpha]);
    }
  });
  return Uint8List.fromList(out);
}

void main() {
  test('un color sólido devuelve ese color', () {
    final c = pickDominantColor(image({const Color(0xffcc2233): 100}))!;
    expect(c, const Color(0xffcc2233));
  });

  test('gana el color vivo aunque haya más gris', () {
    final c = pickDominantColor(image({
      const Color(0xff808080): 70, // gris: no cuenta como color
      const Color(0xff1e5bd8): 30, // azul
    }))!;
    final hue = HSLColor.fromColor(c).hue;
    expect(hue, inInclusiveRange(200, 240));
  });

  test('una portada en blanco y negro no se tiñe', () {
    final c = pickDominantColor(image({Colors.black: 50, Colors.white: 50}))!;
    final hsl = HSLColor.fromColor(c);
    expect(hsl.saturation, lessThan(0.05));
  });

  test('imagen transparente o vacía: sin color', () {
    expect(pickDominantColor(image({Colors.red: 10}, alpha: 0)), isNull);
    expect(pickDominantColor(Uint8List(0)), isNull);
  });

  test('el fondo siempre es oscuro para leer texto blanco', () {
    for (final c in [Colors.yellow, Colors.white, Colors.black, const Color(0xff00ffcc)]) {
      final l = HSLColor.fromColor(backgroundFor(c)).lightness;
      expect(l, inInclusiveRange(0.15, 0.35), reason: '$c');
    }
  });
}
