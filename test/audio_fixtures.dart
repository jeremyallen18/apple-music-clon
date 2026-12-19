import 'dart:convert';
import 'dart:typed_data';

// Archivos de audio mínimos, armados a mano, para las pruebas de etiquetas.
// Traen lo que el paquete de etiquetas pierde al reescribir: letras,
// comentarios, ReplayGain, número de disco o artista del álbum.

const lyrics = 'Lights go out and I can see';

List<int> u32(int v) => [v >> 24 & 0xFF, v >> 16 & 0xFF, v >> 8 & 0xFF, v & 0xFF];
List<int> u32le(int v) => u32(v).reversed.toList();
List<int> syncsafe(int v) => [v >> 21 & 0x7F, v >> 14 & 0x7F, v >> 7 & 0x7F, v & 0x7F];

/// "JPEG" de mentira: para estas pruebas solo importan los bytes.
Uint8List fakeJpeg(int fill, [int size = 3000]) =>
    Uint8List.fromList([0xFF, 0xD8, 0xFF, 0xE0, ...List.filled(size, fill), 0xFF, 0xD9]);

/// ¿Aparece [needle] (texto en Latin-1) dentro de [haystack]?
bool containsText(List<int> haystack, String needle) => indexOfBytes(haystack, latin1.encode(needle)) >= 0;

int indexOfBytes(List<int> haystack, List<int> needle, [int from = 0]) {
  outer:
  for (var i = from; i + needle.length <= haystack.length; i++) {
    for (var k = 0; k < needle.length; k++) {
      if (haystack[i + k] != needle[k]) continue outer;
    }
    return i;
  }
  return -1;
}

// ---------- MP3 ----------

/// MP3 sin etiquetas: 80 cuadros vacíos (MPEG-1 capa III, 128 kbps, 44.1 kHz).
Uint8List silentMp3() {
  final frames = BytesBuilder();
  for (var i = 0; i < 80; i++) {
    frames
      ..add([0xFF, 0xFB, 0x90, 0x64])
      ..add(Uint8List(413));
  }
  return frames.toBytes();
}

/// Marco ID3. En v2.4 el tamaño es "syncsafe", salvo con [plainSize] (como
/// hacían algunas versiones de iTunes).
List<int> id3Frame(int version, String id, List<int> data, {bool plainSize = false}) =>
    [...ascii.encode(id), ...(version == 4 && !plainSize ? syncsafe(data.length) : u32(data.length)), 0, 0, ...data];

List<int> id3Text(String s) => [0, ...latin1.encode(s)];

/// USLT o COMM: idioma, descripción vacía y el texto.
List<int> id3LangText(String s) => [0, ...'spa'.codeUnits, 0, ...latin1.encode(s)];

List<int> id3Picture(Uint8List image) => [0, ...ascii.encode('image/jpeg'), 0, 3, 0, ...image];

/// Etiqueta de un MP3 comprado: datos, letra, comentario, ReplayGain y portada.
List<List<int>> richId3Frames(int version, Uint8List cover) => [
      id3Frame(version, 'TIT2', id3Text('Clocks')),
      id3Frame(version, 'TPE1', id3Text('Coldplay')),
      id3Frame(version, 'TALB', id3Text('A Rush of Blood to the Head')),
      id3Frame(version, 'TPE2', id3Text('Coldplay')),
      id3Frame(version, 'USLT', id3LangText(lyrics)),
      id3Frame(version, 'COMM', id3LangText('Comprado en la tienda')),
      id3Frame(version, 'TXXX', [0, ...latin1.encode('REPLAYGAIN_TRACK_GAIN'), 0, ...latin1.encode('-6.50 dB')]),
      id3Frame(version, 'APIC', id3Picture(cover)),
    ];

/// Etiqueta ID3v2 con [frames] y [padding] bytes de relleno.
Uint8List id3Tag(int version, List<List<int>> frames, {int flags = 0, int padding = 0}) {
  final body = [for (final f in frames) ...f, ...List.filled(padding, 0)];
  return Uint8List.fromList([...'ID3'.codeUnits, version, 0, flags, ...syncsafe(body.length), ...body]);
}

// ---------- FLAC ----------

List<int> flacBlock(int type, List<int> data, {bool last = false}) =>
    [(last ? 0x80 : 0) | type, data.length >> 16 & 0xFF, data.length >> 8 & 0xFF, data.length & 0xFF, ...data];

/// STREAMINFO de 10 segundos: 44.1 kHz, estéreo, 16 bits.
List<int> flacStreamInfo() {
  final b = ByteData(34)
    ..setUint16(0, 4096)
    ..setUint16(2, 4096)
    ..setUint64(10, 44100 << 44 | (2 - 1) << 41 | (16 - 1) << 36 | 441000);
  return b.buffer.asUint8List();
}

List<int> vorbisComments(Map<String, String> comments) {
  final vendor = utf8.encode('reference libFLAC 1.4.3');
  return [
    ...u32le(vendor.length),
    ...vendor,
    ...u32le(comments.length),
    for (final e in comments.entries) ...[
      ...u32le(utf8.encode('${e.key}=${e.value}').length),
      ...utf8.encode('${e.key}=${e.value}')
    ],
  ];
}

List<int> flacPicture(Uint8List image) => [
      ...u32(3),
      ...u32(10),
      ...'image/jpeg'.codeUnits,
      ...u32(0),
      ...u32(0),
      ...u32(0),
      ...u32(0),
      ...u32(0),
      ...u32(image.length),
      ...image
    ];

/// Bloque de comentarios de un FLAC bien etiquetado (con letra y número de disco).
final richVorbis = vorbisComments({
  'TITLE': 'Clocks',
  'ARTIST': 'Coldplay',
  'ALBUM': 'A Rush of Blood to the Head',
  'ALBUMARTIST': 'Coldplay',
  'DISCNUMBER': '2',
  'LYRICS': lyrics,
  'REPLAYGAIN_TRACK_GAIN': '-6.50 dB',
});

/// "Audio" de un FLAC: lo que sigue a los metadatos. Solo importa que no cambie.
final flacAudio = Uint8List.fromList([0xFF, 0xF8, for (var i = 0; i < 2000; i++) i * 13 % 256]);

Uint8List flacFile(Uint8List? cover) => Uint8List.fromList([
      ...'fLaC'.codeUnits,
      ...flacBlock(0, flacStreamInfo()),
      ...flacBlock(4, richVorbis),
      if (cover != null) ...flacBlock(6, flacPicture(cover)),
      ...flacBlock(1, List.filled(64, 0), last: true),
      ...flacAudio,
    ]);

// ---------- M4A ----------

List<int> mp4Box(String type, List<int> content) => [...u32(content.length + 8), ...latin1.encode(type), ...content];

List<int> mp4Text(String type, String text) =>
    mp4Box(type, mp4Box('data', [...u32(1), ...u32(0), ...utf8.encode(text)]));

/// Lo que hay en mdat. Los trozos de audio empiezan en estas posiciones.
final m4aPayload = Uint8List.fromList(List.generate(4000, (i) => i * 7 % 251));
const m4aChunks = [0, 1000, 2000, 3000];

/// M4A mínimo: ftyp, moov (mvhd, una pista con su tabla stco y las etiquetas
/// en udta/meta/ilst) y mdat. Con [moovFirst] el moov va antes del audio, como
/// en los archivos preparados para reproducirse mientras se descargan.
Uint8List m4aFile({required bool moovFirst, Uint8List? cover, bool withTags = true}) {
  final ftyp = mp4Box('ftyp', [...'M4A '.codeUnits, ...u32(0), ...'M4A mp42isom'.codeUnits]);
  final mvhd = mp4Box('mvhd', [0, 0, 0, 0, ...u32(0), ...u32(0), ...u32(1000), ...u32(10000), ...List.filled(80, 0)]);
  final hdlr = mp4Box('hdlr', [...u32(0), ...u32(0), ...'mdirappl'.codeUnits, ...u32(0), ...u32(0), 0]);
  final ilst = mp4Box('ilst', [
    ...mp4Text('©nam', 'Clocks'),
    ...mp4Text('©ART', 'Coldplay'),
    ...mp4Text('©alb', 'A Rush of Blood to the Head'),
    ...mp4Text('aART', 'Coldplay'),
    ...mp4Text('©lyr', lyrics),
    if (cover != null) ...mp4Box('covr', mp4Box('data', [...u32(13), ...u32(0), ...cover])),
    ...mp4Box('----', [
      ...mp4Box('mean', [...u32(0), ...'com.apple.iTunes'.codeUnits]),
      ...mp4Box('name', [...u32(0), ...'replaygain_track_gain'.codeUnits]),
      ...mp4Box('data', [...u32(1), ...u32(0), ...'-6.50 dB'.codeUnits]),
    ]),
  ]);
  final udta = mp4Box('udta', mp4Box('meta', [...u32(0), ...hdlr, ...ilst]));
  List<int> moov(int dataStart) => mp4Box('moov', [
        ...mvhd,
        ...mp4Box(
            'trak',
            mp4Box(
                'mdia',
                mp4Box(
                    'minf',
                    mp4Box(
                        'stbl',
                        mp4Box('stco', [
                          ...u32(0),
                          ...u32(m4aChunks.length),
                          for (final c in m4aChunks) ...u32(dataStart + c),
                        ]))))),
        if (withTags) ...udta,
      ]);
  final mdat = mp4Box('mdat', m4aPayload);
  if (!moovFirst) return Uint8List.fromList([...ftyp, ...mdat, ...moov(ftyp.length + 8)]);
  final dataStart = ftyp.length + moov(0).length + 8;
  return Uint8List.fromList([...ftyp, ...moov(dataStart), ...mdat]);
}

/// Desplazamientos de la tabla stco de [file].
List<int> stcoOffsets(Uint8List file) {
  final at = indexOfBytes(file, 'stco'.codeUnits);
  final data = ByteData.sublistView(file);
  final count = data.getUint32(at + 8);
  return [for (var i = 0; i < count; i++) data.getUint32(at + 12 + i * 4)];
}
