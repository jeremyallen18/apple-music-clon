import 'package:flutter_test/flutter_test.dart';
import 'package:musicplayer/models/collections.dart';
import 'package:musicplayer/models/song.dart';
import 'package:musicplayer/utils/format.dart';

/// La versión anterior de [sortKey], como referencia.
String _reference(String text) {
  const accents = {
    'á': 'a', 'à': 'a', 'ä': 'a', 'â': 'a', 'é': 'e', 'è': 'e', 'ë': 'e', 'ê': 'e', //
    'í': 'i', 'ì': 'i', 'ï': 'i', 'î': 'i', 'ó': 'o', 'ò': 'o', 'ö': 'o', 'ô': 'o', //
    'ú': 'u', 'ù': 'u', 'ü': 'u', 'û': 'u', 'ç': 'c',
  };
  final out = StringBuffer();
  for (final ch in text.toLowerCase().split('')) {
    out.write(accents[ch] ?? ch);
  }
  return out.toString();
}

void main() {
  test('sortKey da lo mismo que la versión anterior', () {
    const samples = [
      '',
      'Hello World',
      'Ánimo',
      'ÉXITOS DE CANCIÓN',
      'Pingüino Ça va',
      'Mañana', // La ñ se conserva.
      'Ølstykke ß',
      'Canción 🎵 con emoji',
      '日本語のタイトル',
      'ÀÈÌÒÙ àèìòù ÂÊÎÔÛ äëïöü',
    ];
    for (final s in samples) {
      expect(sortKey(s), _reference(s), reason: s);
    }
  });

  test('el orden alfabético ignora acentos y mayúsculas', () {
    Song song(String title) => Song(path: '/m/$title.mp3', title: title, artist: 'a', album: 'b');
    final sorted = sortSongs([song('Zeta'), song('ámbar'), song('Beta'), song('Alfa')], SongSort.title);
    expect(sorted.map((s) => s.title), ['Alfa', 'ámbar', 'Beta', 'Zeta']);
  });

  test('la ñ se ordena entre la n y la o', () {
    Song song(String title) => Song(path: '/m/$title.mp3', title: title, artist: 'a', album: 'b');
    final titles = ['Oasis', 'Ñandú', 'Nube', 'Zafiro', 'Niño', 'Ninguno', 'Nz'];
    final sorted = sortSongs([for (final t in titles) song(t)], SongSort.title);
    expect(sorted.map((s) => s.title), ['Ninguno', 'Niño', 'Nube', 'Nz', 'Ñandú', 'Oasis', 'Zafiro']);
    // Para buscar, la ñ se conserva.
    expect(sortKey('Ñandú'), 'ñandu');
  });

  test('Song.folder acepta los dos separadores', () {
    expect(const Song(path: '/a/b/c.mp3', title: 't', artist: 'a', album: 'b').folder, '/a/b');
    expect(const Song(path: r'C:\m\c.mp3', title: 't', artist: 'a', album: 'b').folder, r'C:\m');
  });
}
