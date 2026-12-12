import 'dart:io';
import 'dart:typed_data';

import 'package:audio_metadata_reader/audio_metadata_reader.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:musicplayer/models/song.dart';
import 'package:musicplayer/services/library_service.dart';
import 'package:musicplayer/services/tag_editor.dart';

/// WAV válido de medio segundo de silencio (8 kHz, mono, 16 bits), sin etiquetas.
Uint8List silentWav() {
  const samples = 4000;
  const dataSize = samples * 2;
  final b = ByteData(44 + dataSize);
  void str(int at, String s) {
    for (var i = 0; i < s.length; i++) {
      b.setUint8(at + i, s.codeUnitAt(i));
    }
  }

  str(0, 'RIFF');
  b.setUint32(4, 36 + dataSize, Endian.little);
  str(8, 'WAVE');
  str(12, 'fmt ');
  b.setUint32(16, 16, Endian.little);
  b.setUint16(20, 1, Endian.little); // PCM
  b.setUint16(22, 1, Endian.little); // mono
  b.setUint32(24, 8000, Endian.little);
  b.setUint32(28, 16000, Endian.little);
  b.setUint16(32, 2, Endian.little);
  b.setUint16(34, 16, Endian.little);
  str(36, 'data');
  b.setUint32(40, dataSize, Endian.little);
  return b.buffer.asUint8List();
}

Song songAt(File f) {
  final stat = f.statSync();
  return LibraryService.readSong(f, stat.modified.millisecondsSinceEpoch, stat.size);
}

void main() {
  late Directory dir;
  late String tmp;

  setUp(() {
    dir = Directory.systemTemp.createTempSync('tags_test');
    tmp = (Directory('${dir.path}/tmp')..createSync()).path;
  });
  tearDown(() => dir.deleteSync(recursive: true));

  test('solo se ofrecen los formatos que se pueden escribir', () {
    expect(TagEditor.canEdit('/m/a.MP3'), isTrue);
    expect(TagEditor.canEdit('/m/a.flac'), isTrue);
    expect(TagEditor.canEdit('/m/a.ogg'), isFalse);
    expect(TagEditor.canEdit('/m/sin_extension'), isFalse);
  });

  test('reconoce PNG y usa JPEG para lo demás', () {
    expect(TagEditor.imageMime(Uint8List.fromList([0x89, 0x50, 0x4E, 0x47, 0x0D])), 'image/png');
    expect(TagEditor.imageMime(Uint8List.fromList([0xFF, 0xD8, 0xFF, 0xE0, 0x00])), 'image/jpeg');
  });

  test('escribe los datos en un WAV y la canción se lee con ellos', () {
    final file = File('${dir.path}/pista.wav')..writeAsBytesSync(silentWav());
    final before = songAt(file).copyWith(addedMs: 42);
    expect(before.title, 'pista'); // Sin etiquetas: el nombre del archivo.

    final after = TagEditor.saveSync(
      before,
      const TagEdit(title: 'Manana', artist: 'Ana', album: 'Uno', year: 2020, trackNumber: 3, genres: ['Rock']),
      tmp,
    );
    expect(after.title, 'Manana');
    expect(after.artist, 'Ana');
    expect(after.album, 'Uno');
    expect(after.addedMs, 42); // Conserva la fecha de alta.
    expect(songAt(file).title, 'Manana');
    expect(Directory(tmp).listSync(), isEmpty); // La copia de trabajo se borra.

    // WAV no guarda acentos: se avisa sin tocar el archivo.
    final bytes = file.readAsBytesSync();
    expect(
      () => TagEditor.saveSync(after, const TagEdit(title: 'Mañana', artist: 'Ana', album: 'Uno'), tmp),
      throwsA(isA<TagEditException>().having((e) => e.message, 'message', contains('acentos'))),
    );
    expect(file.readAsBytesSync(), bytes);
  });

  test('a un MP3 sin etiquetas se le agrega una cabecera ID3', () {
    final frames = BytesBuilder();
    for (var i = 0; i < 80; i++) {
      frames
        ..add([0xFF, 0xFB, 0x90, 0x64]) // MPEG-1 capa III, 128 kbps, 44.1 kHz.
        ..add(Uint8List(413));
    }
    final file = File('${dir.path}/sin_tags.mp3')..writeAsBytesSync(frames.toBytes());
    final after = TagEditor.saveSync(songAt(file), const TagEdit(title: 'Hola', artist: 'Ana', album: ''), tmp);
    expect(after.title, 'Hola');
    expect(after.artist, 'Ana');
    expect(after.album, kUnknownAlbum);
    expect(String.fromCharCodes(file.readAsBytesSync().take(3)), 'ID3');
  });

  test('el formato se detecta por el contenido, no por la extensión', () {
    expect(TagEditor.containerOf([0, 0, 0, 0x18, ...'ftypM4A '.codeUnits]), AudioContainer.mp4);
    expect(TagEditor.containerOf('fLaC'.codeUnits), AudioContainer.flac);
    expect(TagEditor.containerOf(silentWav().sublist(0, 12)), AudioContainer.wav);
    expect(TagEditor.containerOf([0xFF, 0xFB, 0x90, 0x64]), AudioContainer.mp3);

    // Un WAV con nombre .mp3 no recibe una cabecera ID3 al editarlo.
    final file = File('${dir.path}/en_realidad_wav.mp3')..writeAsBytesSync(silentWav());
    TagEditor.saveSync(songAt(file), const TagEdit(title: 'Nueva', artist: 'Yo', album: ''), tmp);
    final info = TagEditor.inspect(file);
    expect(info.id3Length, 0);
    expect(info.container, AudioContainer.wav);
    expect(songAt(file).title, 'Nueva');
  });

  test('repara un archivo al que se le agregó un ID3 sin ser MP3 y conserva los datos', () {
    // Lo que hacía la versión anterior: cabecera ID3 delante de un WAV llamado .mp3.
    final file = File('${dir.path}/roto_por_id3.mp3')
      ..writeAsBytesSync([0x49, 0x44, 0x33, 4, 0, 0, 0, 0, 0, 0, ...silentWav()]);
    updateMetadata(file, (m) {
      m.setTitle('Editada');
      m.setArtist('Artista');
    });
    expect(TagEditor.inspect(file).id3Length, greaterThan(10));

    expect(TagEditor.repairSync(file.path, tmp), isTrue);
    final info = TagEditor.inspect(file);
    expect(info.id3Length, 0);
    expect(info.container, AudioContainer.wav);
    expect(String.fromCharCodes(file.readAsBytesSync().sublist(0, 4)), 'RIFF');
    final song = songAt(file);
    expect(song.title, 'Editada');
    expect(song.artist, 'Artista');

    // Un archivo sano no se toca.
    expect(TagEditor.repairSync(file.path, tmp), isFalse);
    expect(Directory(tmp).listSync(), isEmpty);
  });

  test('si el archivo no se puede editar, queda intacto', () {
    // Datos que no son un formato reconocible.
    final bytes = Uint8List.fromList(List.generate(2048, (i) => (i * 7) % 256));
    final file = File('${dir.path}/roto.m4a')..writeAsBytesSync(bytes);
    final song = Song(path: file.path, title: 'roto', artist: kUnknownArtist, album: kUnknownAlbum);

    expect(
      () => TagEditor.saveSync(song, const TagEdit(title: 'Nuevo', artist: '', album: ''), tmp),
      throwsA(isA<TagEditException>()),
    );
    expect(file.readAsBytesSync(), bytes);
    expect(Directory(tmp).listSync(), isEmpty);
  });
}
