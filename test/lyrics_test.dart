import 'package:flutter_test/flutter_test.dart';
import 'package:musicplayer/models/lyrics.dart';

void main() {
  test('LRC: tiempos, varios tiempos por línea, offset y etiquetas', () {
    final lyrics = parseLyrics('''
\uFEFF[ar:Artista]
[ti:Título]
[offset:+500]
[00:12.50]Primera línea
[00:05.1][01:00.123]Estribillo
[00:20.00]
''', source: 'prueba')!;
    expect(lyrics.isSynced, isTrue);
    expect(lyrics.lines.map((l) => l.text), ['Estribillo', 'Primera línea', '', 'Estribillo']);
    // Offset +500 ms adelanta la letra.
    expect(lyrics.lines.map((l) => l.time.inMilliseconds), [4600, 12000, 19500, 59623]);
  });

  test('indexAt encuentra la línea actual', () {
    final lyrics = parseLyrics('[00:01.00]a\n[00:05.00]b\n[00:09.00]c', source: 'p')!;
    expect(lyrics.indexAt(Duration.zero), -1);
    expect(lyrics.indexAt(const Duration(seconds: 1)), 0);
    expect(lyrics.indexAt(const Duration(seconds: 7)), 1);
    expect(lyrics.indexAt(const Duration(minutes: 5)), 2);
  });

  test('texto simple y vacío', () {
    final plain = parseLyrics('Hola\r\nmundo\n', source: 'p')!;
    expect(plain.isSynced, isFalse);
    expect(plain.plain, 'Hola\nmundo');
    expect(parseLyrics('  \n [ar:Solo etiquetas] ', source: 'p'), isNull);
  });
}
