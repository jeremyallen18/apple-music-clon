import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:musicplayer/models/song.dart';
import 'package:musicplayer/services/library_service.dart';

import 'audio_fixtures.dart';

void main() {
  test('Song se guarda y se lee igual en JSON', () {
    const song = Song(
      path: '/m/a.mp3', title: 'A', artist: 'B', album: 'C', albumArtist: 'D',
      duration: Duration(seconds: 90), trackNumber: 3, discNumber: 1, year: 2020,
      modifiedMs: 123, size: 456,
    );
    final back = Song.fromJson(song.toJson());
    expect(back.toJson(), song.toJson());
  });

  test('un MP3 sin año no queda con el año 0, tampoco desde una caché vieja', () {
    final dir = Directory.systemTemp.createTempSync('year_test');
    addTearDown(() => dir.deleteSync(recursive: true));
    final file = File('${dir.path}/clocks.mp3')
      ..writeAsBytesSync([
        ...id3Tag(3, [id3Frame(3, 'TIT2', id3Text('Clocks'))]),
        ...silentMp3(),
      ]);
    final song = LibraryService.readSong(file, 0, file.lengthSync());
    expect(song.title, 'Clocks');
    expect(song.year, isNull); // Con 0, el editor no dejaba guardar y el álbum mostraba "0".
    expect(Song.fromJson({...song.toJson(), 'y': 0}).year, isNull);
    expect(Song.fromJson({...song.toJson(), 'y': 2002}).year, 2002);
  });

  group('escaneo incremental', () {
    late Directory dir;
    setUp(() => dir = Directory.systemTemp.createTempSync('scan_test'));
    tearDown(() => dir.deleteSync(recursive: true));

    test('reutiliza lo que no cambió y detecta altas, cambios y bajas', () async {
      File('${dir.path}/uno.mp3').writeAsStringSync('x');
      File('${dir.path}/dos.mp3').writeAsStringSync('x');
      File('${dir.path}/notas.txt').writeAsStringSync('no es audio');
      Directory('${dir.path}/.oculta').createSync();
      File('${dir.path}/.oculta/tres.mp3').writeAsStringSync('x');

      final (first, changed1) = await LibraryService.scan([dir.path]);
      expect(changed1, isTrue);
      // Sin etiquetas legibles, el título es el nombre del archivo.
      expect(first.map((s) => s.title), ['dos', 'uno']);

      final (second, changed2) = await LibraryService.scan([dir.path], previous: first);
      expect(changed2, isFalse);

      File('${dir.path}/cuatro.mp3').writeAsStringSync('x');
      final (third, changed3) = await LibraryService.scan([dir.path], previous: second);
      expect(changed3, isTrue);
      expect(third, hasLength(3));

      File('${dir.path}/uno.mp3').writeAsStringSync('más largo');
      final (_, changed4) = await LibraryService.scan([dir.path], previous: third);
      expect(changed4, isTrue);

      File('${dir.path}/dos.mp3').deleteSync();
      final (fifth, changed5) = await LibraryService.scan([dir.path], previous: third);
      expect(changed5, isTrue);
      expect(fifth.map((s) => s.title), isNot(contains('dos')));
    });
  });
}
