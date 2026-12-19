import 'dart:io';
import 'dart:typed_data';

import 'package:audio_metadata_reader/audio_metadata_reader.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:musicplayer/services/cover_writer.dart';

import 'audio_fixtures.dart';

void main() {
  late Directory dir;
  setUp(() => dir = Directory.systemTemp.createTempSync('cover_writer_test'));
  tearDown(() => dir.deleteSync(recursive: true));

  /// Lee [bytes] con el paquete de etiquetas, como lo hace la app.
  AudioMetadata read(Uint8List bytes, String ext) {
    final file = File('${dir.path}/pista_${DateTime.now().microsecondsSinceEpoch}$ext')..writeAsBytesSync(bytes);
    return readMetadata(file, getImage: true);
  }

  /// Lo que cambiar la portada no debe tocar.
  Object unchanged(AudioMetadata m) => (
        m.title,
        m.artist,
        m.album,
        m.albumArtist,
        m.year,
        m.trackNumber,
        m.discNumber,
        m.genres.join('|'),
        m.lyrics,
        m.duration,
      );

  final oldCover = fakeJpeg(1);
  final newCover = fakeJpeg(2, 5000);

  group('MP3', () {
    for (final version in [3, 4]) {
      test('ID3v2.$version: cambia la portada y conserva letra, comentario y ReplayGain', () {
        final audio = silentMp3();
        final file = Uint8List.fromList([...id3Tag(version, richId3Frames(version, oldCover), padding: 256), ...audio]);
        final before = read(file, '.mp3');
        expect([before.title, before.lyrics], ['Clocks', lyrics]);

        final out = replaceCover(file, newCover);
        final meta = read(out, '.mp3');
        expect(meta.pictures.single.bytes, newCover);
        expect(meta.pictures.single.mimetype, 'image/jpeg');
        expect(unchanged(meta), unchanged(before));
        expect(containsText(out, 'Comprado en la tienda'), isTrue);
        expect(containsText(out, 'REPLAYGAIN_TRACK_GAIN'), isTrue);
        expect(out[3], version); // Misma versión de ID3.
        expect(out.sublist(out.length - audio.length), audio); // El audio no se toca.

        final removed = read(replaceCover(file, null), '.mp3');
        expect(removed.pictures, isEmpty);
        expect(removed.lyrics, lyrics);
      });
    }

    test('ID3v2.4 con tamaños de 32 bits normales (como algunos iTunes): se leen y se arreglan', () {
      final frames = [
        id3Frame(4, 'TIT2', id3Text('Clocks')),
        // 300 bytes: sus 4 bytes también parecen "syncsafe", pero dirían 172.
        id3Frame(4, 'TXXX', [0, ...'NOTA'.codeUnits, 0, ...List.filled(294, 0x61)], plainSize: true),
        id3Frame(4, 'USLT', id3LangText(lyrics), plainSize: true),
        id3Frame(4, 'APIC', id3Picture(oldCover), plainSize: true),
      ];
      final out = replaceCover(Uint8List.fromList([...id3Tag(4, frames), ...silentMp3()]), newCover);
      final meta = read(out, '.mp3');
      expect(meta.title, 'Clocks');
      expect(meta.lyrics, lyrics);
      expect(meta.pictures.single.bytes, newCover);
    });

    test('ID3v2.3 desincronizado: se resincroniza y se guarda sin la marca', () {
      final coverWithFF =
          Uint8List.fromList([0xFF, 0xD8, 0xFF, 0x00, 0xFF, 0xE0, ...List.filled(500, 0xFF), 0xFF, 0xD9]);
      final body = [for (final f in richId3Frames(3, coverWithFF)) ...f];
      // Desincronizar: un 0x00 después de cada 0xFF.
      final unsynced = [
        for (final b in body) ...(b == 0xFF ? [0xFF, 0x00] : [b])
      ];
      final tag = [...'ID3'.codeUnits, 3, 0, 0x80, ...syncsafe(unsynced.length), ...unsynced];
      final out = replaceCover(Uint8List.fromList([...tag, ...silentMp3()]), newCover);
      expect(out[5], 0); // Sin marcas.
      final meta = read(out, '.mp3');
      expect(meta.title, 'Clocks');
      expect(meta.lyrics, lyrics);
      expect(meta.pictures.single.bytes, newCover);
    });

    test('una etiqueta vacía recibe la portada', () {
      final out = replaceCover(Uint8List.fromList([...id3Tag(4, []), ...silentMp3()]), newCover);
      expect(read(out, '.mp3').pictures.single.bytes, newCover);
    });

    test('ID3v2.2 no se sabe editar: se rechaza', () {
      final file = Uint8List.fromList([...'ID3'.codeUnits, 2, 0, 0, ...syncsafe(0), ...silentMp3()]);
      expect(() => replaceCover(file, newCover), throwsFormatException);
    });
  });

  group('FLAC', () {
    test('cambia la portada y conserva letra, número de disco y ReplayGain', () {
      final before = read(flacFile(oldCover), '.flac');
      final out = replaceCover(flacFile(oldCover), newCover);
      final meta = read(out, '.flac');
      expect(meta.pictures.single.bytes, newCover);
      expect([meta.title, meta.artist, meta.albumArtist, meta.discNumber], ['Clocks', 'Coldplay', 'Coldplay', 2]);
      expect(meta.lyrics, lyrics);
      expect(meta.duration, const Duration(seconds: 10));
      expect(unchanged(meta), unchanged(before));
      expect(indexOfBytes(out, richVorbis), greaterThan(0)); // Los comentarios, intactos (con su "vendor").
      expect(out.sublist(out.length - flacAudio.length), flacAudio);

      // Un solo bloque de imagen y la marca de "último" solo en el último bloque.
      var offset = 4;
      final types = <int>[];
      var last = false;
      while (!last) {
        last = out[offset] & 0x80 != 0;
        types.add(out[offset] & 0x7F);
        offset += 4 + (out[offset + 1] << 16 | out[offset + 2] << 8 | out[offset + 3]);
      }
      expect(types, [0, 4, 6, 1]); // La portada va antes del relleno.
      expect(offset, out.length - flacAudio.length);
    });

    test('quita la portada y agrega una donde no había', () {
      final removed = read(replaceCover(flacFile(oldCover), null), '.flac');
      expect(removed.pictures, isEmpty);
      expect(removed.lyrics, lyrics);
      expect(read(replaceCover(flacFile(null), newCover), '.flac').pictures.single.bytes, newCover);
    });
  });

  group('M4A', () {
    /// Los trozos de audio siguen apuntando a los mismos bytes.
    void expectChunksIntact(Uint8List out) {
      final offsets = stcoOffsets(out);
      for (var i = 0; i < m4aChunks.length; i++) {
        expect(out.sublist(offsets[i], offsets[i] + 64), m4aPayload.sublist(m4aChunks[i], m4aChunks[i] + 64));
      }
    }

    for (final moovFirst in [true, false]) {
      test('moov ${moovFirst ? 'antes' : 'después'} del audio: cambia la portada y conserva el resto', () {
        final file = m4aFile(moovFirst: moovFirst, cover: oldCover);
        final before = read(file, '.m4a');
        expect(before.pictures.single.bytes, oldCover);
        final out = replaceCover(file, newCover);
        final meta = read(out, '.m4a');
        expect(meta.pictures.single.bytes, newCover);
        expect([meta.title, meta.artist, meta.album], ['Clocks', 'Coldplay', 'A Rush of Blood to the Head']);
        expect(meta.lyrics, lyrics);
        expect(meta.duration, const Duration(seconds: 10));
        expect(unchanged(meta), unchanged(before));
        expect(indexOfBytes(out, mp4Text('aART', 'Coldplay')), greaterThan(0)); // Artista del álbum.
        expect(containsText(out, 'replaygain_track_gain'), isTrue);
        expectChunksIntact(out);
        if (moovFirst) {
          expect(stcoOffsets(out), isNot(stcoOffsets(file))); // El audio se corrió y la tabla lo sigue.
        } else {
          expect(stcoOffsets(out), stcoOffsets(file));
        }

        final removed = replaceCover(file, null);
        expect(read(removed, '.m4a').pictures, isEmpty);
        expectChunksIntact(removed);
      });
    }

    test('agrega la portada a un M4A que no tenía', () {
      final out = replaceCover(m4aFile(moovFirst: true), newCover);
      expect(read(out, '.m4a').pictures.single.bytes, newCover);
      expectChunksIntact(out);
    });

    test('sin etiquetas (ilst) o fragmentado: se rechaza', () {
      expect(() => replaceCover(m4aFile(moovFirst: true, withTags: false), newCover), throwsFormatException);
      final fragmented = Uint8List.fromList([...m4aFile(moovFirst: true), ...mp4Box('moof', List.filled(8, 0))]);
      expect(() => replaceCover(fragmented, newCover), throwsFormatException);
    });
  });

  test('un formato sin portada editable se rechaza', () {
    expect(() => replaceCover(Uint8List.fromList('OggS'.codeUnits + List.filled(100, 0)), newCover),
        throwsFormatException);
  });
}
