import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

/// Tipo de imagen según sus primeros bytes (PNG o, si no, JPEG).
String coverMime(Uint8List bytes) =>
    bytes.length > 4 && bytes[0] == 0x89 && bytes[1] == 0x50 && bytes[2] == 0x4E && bytes[3] == 0x47
        ? 'image/png'
        : 'image/jpeg';

/// Cambia solo la portada de un MP3, FLAC o M4A y deja intacto todo lo demás.
///
/// El paquete de etiquetas reescribe la etiqueta entera y pierde lo que no
/// conoce: las letras y los comentarios de un MP3, la letra y el número de
/// disco de un FLAC, el artista del álbum de un M4A… Aquí se reemplazan solo
/// los bloques de imagen; el resto del archivo se copia byte por byte.
///
/// Recibe los bytes del archivo y devuelve los nuevos. Con [cover] null se
/// quitan las portadas. Un MP3 debe empezar con su etiqueta ID3v2 (aunque
/// esté vacía). Lanza [FormatException] si el archivo no tiene la estructura
/// esperada: en ese caso no se debe escribir nada.
Uint8List replaceCover(Uint8List file, Uint8List? cover) {
  if (_ascii(file, 0, 3) == 'ID3') return _replaceInId3(file, cover);
  if (_ascii(file, 0, 4) == 'fLaC') return _replaceInFlac(file, cover);
  if (_ascii(file, 4, 8) == 'ftyp') return _replaceInMp4(file, cover);
  throw const FormatException('Formato sin portada editable');
}

// ---------- MP3 (ID3v2.3 y ID3v2.4) ----------

/// Copia todos los marcos menos las imágenes (APIC) y agrega la portada nueva.
Uint8List _replaceInId3(Uint8List file, Uint8List? cover) {
  if (file.length < 10) throw const FormatException('ID3 truncado');
  final version = file[3];
  final flags = file[5];
  if (version != 3 && version != 4) throw FormatException('ID3v2.$version no se sabe editar');
  // En v2.4 la desincronización va marco por marco: quitar la marca general
  // podría dejar marcos que nadie vuelva a sincronizar.
  if (version == 4 && flags & 0x80 != 0) throw const FormatException('ID3v2.4 desincronizado');
  final size = _syncsafe(file, 6);
  final tagEnd = 10 + size + (version == 4 && flags & 0x10 != 0 ? 10 : 0); // Pie de página.
  if (tagEnd > file.length) throw const FormatException('ID3 más largo que el archivo');

  var body = Uint8List.sublistView(file, 10, 10 + size);
  if (flags & 0x80 != 0) body = _resync(body); // v2.3: la etiqueta entera.
  var offset = 0;
  if (flags & 0x40 != 0) {
    // El encabezado extendido (CRC, restricciones) se descarta: su CRC dejaría de valer.
    if (body.length < 4) throw const FormatException('Encabezado extendido truncado');
    offset = version == 3 ? 4 + _uint32(body, 0) : _syncsafe(body, 0);
  }

  final frames = <Uint8List>[];
  while (offset + 10 <= body.length && body[offset] != 0) {
    if (!_isFrameId(body, offset)) throw const FormatException('Marco ID3 inválido');
    final end = offset + 10 + (version == 4 ? _frameSize24(body, offset) : _uint32(body, offset + 4));
    if (end > body.length) throw const FormatException('Marco ID3 más largo que la etiqueta');
    if (_ascii(body, offset, offset + 4) != 'APIC') {
      final frame = Uint8List.fromList(Uint8List.sublistView(body, offset, end));
      // En v2.4 el tamaño se vuelve a escribir "syncsafe": arregla los que venían mal.
      if (version == 4) frame.setAll(4, _syncsafeBytes(end - offset - 10));
      frames.add(frame);
    }
    offset = end;
  }
  if (cover != null) frames.add(_id3Frame(version, 'APIC', _apicData(cover)));

  final newBody = _concat(frames);
  final header = Uint8List(10)
    ..setAll(0, 'ID3'.codeUnits)
    ..[3] = version // Misma versión; revisión y marcas en 0.
    ..setAll(6, _syncsafeBytes(newBody.length));
  return _concat([header, newBody, Uint8List.sublistView(file, tagEnd)]);
}

/// Tamaño de un marco v2.4. Debería ser "syncsafe", pero hay etiquetas (de
/// versiones viejas de iTunes, por ejemplo) con enteros de 32 bits normales.
int _frameSize24(Uint8List body, int offset) {
  final syncsafe = _syncsafe(body, offset + 4);
  final plain = _uint32(body, offset + 4);
  final validSyncsafe = [for (var i = 4; i < 8; i++) body[offset + i]].every((b) => b < 0x80);
  if (syncsafe == plain || !validSyncsafe) return plain;
  bool fits(int size) {
    final next = offset + 10 + size;
    return next == body.length || (next < body.length && (body[next] == 0 || _isFrameId(body, next)));
  }

  return fits(syncsafe) || !fits(plain) ? syncsafe : plain;
}

/// APIC: texto en ISO-8859-1, tipo MIME, "portada frontal" y sin descripción.
Uint8List _apicData(Uint8List cover) => _concat([
      Uint8List.fromList([0, ...ascii.encode(coverMime(cover)), 0, 3, 0]),
      cover,
    ]);

Uint8List _id3Frame(int version, String id, Uint8List data) {
  final header = Uint8List(10)..setAll(0, ascii.encode(id));
  if (version == 4) {
    header.setAll(4, _syncsafeBytes(data.length));
  } else {
    ByteData.sublistView(header).setUint32(4, data.length);
  }
  return _concat([header, data]);
}

bool _isFrameId(Uint8List b, int at) {
  if (at + 4 > b.length) return false;
  for (var i = at; i < at + 4; i++) {
    final c = b[i];
    if (!(c >= 0x41 && c <= 0x5A) && !(c >= 0x30 && c <= 0x39)) return false;
  }
  return true;
}

/// Deshace la desincronización de ID3: quita el 0x00 que va después de cada 0xFF.
Uint8List _resync(Uint8List data) {
  final out = BytesBuilder(copy: false);
  var start = 0;
  for (var i = 0; i + 1 < data.length; i++) {
    if (data[i] == 0xFF && data[i + 1] == 0x00) {
      out.add(Uint8List.sublistView(data, start, i + 1));
      start = i + 2;
      i++;
    }
  }
  out.add(Uint8List.sublistView(data, start));
  return out.takeBytes();
}

int _syncsafe(Uint8List b, int at) =>
    (b[at] & 0x7F) << 21 | (b[at + 1] & 0x7F) << 14 | (b[at + 2] & 0x7F) << 7 | (b[at + 3] & 0x7F);

Uint8List _syncsafeBytes(int value) {
  if (value >= 1 << 28) throw const FormatException('Etiqueta ID3 demasiado grande');
  return Uint8List.fromList([value >> 21 & 0x7F, value >> 14 & 0x7F, value >> 7 & 0x7F, value & 0x7F]);
}

// ---------- FLAC ----------

/// Copia todos los bloques de metadatos menos las imágenes (PICTURE) y agrega
/// la portada nueva antes del relleno.
Uint8List _replaceInFlac(Uint8List file, Uint8List? cover) {
  final blocks = <(int, Uint8List)>[];
  var offset = 4;
  var last = false;
  while (!last) {
    if (offset + 4 > file.length) throw const FormatException('FLAC truncado');
    last = file[offset] & 0x80 != 0;
    final type = file[offset] & 0x7F;
    final end = offset + 4 + (file[offset + 1] << 16 | file[offset + 2] << 8 | file[offset + 3]);
    if (type == 127 || end > file.length) throw const FormatException('Bloque FLAC inválido');
    if (type != 6) blocks.add((type, Uint8List.sublistView(file, offset + 4, end)));
    offset = end;
  }
  if (blocks.isEmpty || blocks.first.$1 != 0) throw const FormatException('FLAC sin STREAMINFO');
  if (cover != null) {
    final padding = blocks.indexWhere((b) => b.$1 == 1);
    blocks.insert(padding < 0 ? blocks.length : padding, (6, _flacPicture(cover)));
  }

  final out = BytesBuilder(copy: false)..add(Uint8List.sublistView(file, 0, 4));
  for (final (i, (type, data)) in blocks.indexed) {
    if (data.length >= 1 << 24) throw const FormatException('Bloque FLAC demasiado grande');
    out
      ..addByte((i == blocks.length - 1 ? 0x80 : 0) | type) // Solo el último lleva la marca.
      ..add([data.length >> 16 & 0xFF, data.length >> 8 & 0xFF, data.length & 0xFF])
      ..add(data);
  }
  out.add(Uint8List.sublistView(file, offset));
  return out.takeBytes();
}

/// PICTURE: "portada frontal", tipo MIME, sin descripción y el tamaño de la
/// imagen en 0 (ancho, alto, profundidad y colores), como el paquete de etiquetas.
Uint8List _flacPicture(Uint8List cover) {
  final mime = ascii.encode(coverMime(cover));
  return _concat(
      [_u32(3), _u32(mime.length), mime, _u32(0), _u32(0), _u32(0), _u32(0), _u32(0), _u32(cover.length), cover]);
}

// ---------- M4A (MP4) ----------

typedef _Box = ({String type, int start, int header, int end});

/// Cambia la caja `covr` dentro de moov/udta/meta/ilst. Si el moov va antes
/// del audio y cambia de tamaño, se corren los desplazamientos de los trozos
/// de audio (stco/co64) para que sigan apuntando a los mismos bytes.
Uint8List _replaceInMp4(Uint8List file, Uint8List? cover) {
  final top = _boxes(file, 0, file.length);
  if (top.any((b) => b.type == 'moof')) throw const FormatException('M4A fragmentado');
  final moov = top.firstWhere((b) => b.type == 'moov', orElse: () => throw const FormatException('M4A sin moov'));
  final rebuilt = _withNewIlst(file, moov, cover);
  if (rebuilt == null) throw const FormatException('M4A sin etiquetas (ilst)');
  final delta = rebuilt.length - (moov.end - moov.start);
  if (delta != 0) {
    // Todo lo que seguía al moov se corre [delta] bytes.
    final data = ByteData.sublistView(rebuilt);
    for (final at in _chunkEntries(rebuilt, 0)) {
      final old = at.wide ? data.getUint64(at.offset) : data.getUint32(at.offset);
      if (old < moov.end) continue;
      final shifted = old + delta;
      if (!at.wide && shifted > 0xFFFFFFFF) throw const FormatException('Desplazamiento fuera de rango');
      at.wide ? data.setUint64(at.offset, shifted) : data.setUint32(at.offset, shifted);
    }
  }
  final result = _concat([Uint8List.sublistView(file, 0, moov.start), rebuilt, Uint8List.sublistView(file, moov.end)]);
  _checkChunks(file, moov.start, result, moov.start);
  return result;
}

/// [box] con su `ilst` cambiado, o null si no tiene ninguno. Solo se rearma el
/// camino hasta el ilst; lo demás se copia tal cual.
Uint8List? _withNewIlst(Uint8List file, _Box box, Uint8List? cover) {
  final content = box.start + box.header;
  if (box.type == 'ilst') {
    final items = <Uint8List>[
      for (final item in _boxes(file, content, box.end))
        if (item.type != 'covr') Uint8List.sublistView(file, item.start, item.end),
    ];
    if (cover != null) {
      // Caja data: versión 0, tipo 13 (JPEG) o 14 (PNG), idioma 0 y la imagen.
      final type = coverMime(cover) == 'image/png' ? 14 : 13;
      items.add(_mp4Box('covr', _mp4Box('data', _concat([_u32(type), _u32(0), cover]))));
    }
    return _mp4Box('ilst', _concat(items));
  }
  if (box.type != 'moov' && box.type != 'udta' && box.type != 'meta') return null;
  // meta suele empezar con 4 bytes de versión y marcas, pero hay archivos sin ellos.
  final children = box.type == 'meta' && !_looksLikeBox(file, content, box.end) ? content + 4 : content;
  for (final child in _boxes(file, children, box.end)) {
    final replaced = _withNewIlst(file, child, cover);
    if (replaced != null) {
      return _mp4Box(
        box.type,
        _concat([
          Uint8List.sublistView(file, content, child.start),
          replaced,
          Uint8List.sublistView(file, child.end, box.end),
        ]),
      );
    }
  }
  return null;
}

/// Cajas seguidas entre [from] y [to]. Menos de 8 bytes sueltos al final (por
/// ejemplo, el 0 de 32 bits con que algunos programas cierran udta) se ignoran.
List<_Box> _boxes(Uint8List data, int from, int to) {
  final boxes = <_Box>[];
  var offset = from;
  while (offset + 8 <= to) {
    var size = _uint32(data, offset);
    var header = 8;
    if (size == 1) {
      if (offset + 16 > to) throw const FormatException('Caja MP4 truncada');
      size = ByteData.sublistView(data).getUint64(offset + 8);
      header = 16;
    } else if (size == 0) {
      size = to - offset; // Hasta el final de la caja que la contiene.
    }
    if (size < header || size > to - offset) throw const FormatException('Caja MP4 inválida');
    boxes.add((type: _ascii(data, offset + 4, offset + 8), start: offset, header: header, end: offset + size));
    offset += size;
  }
  return boxes;
}

bool _looksLikeBox(Uint8List data, int at, int limit) {
  if (at + 8 > limit) return false;
  final size = _uint32(data, at);
  return size >= 8 && size <= limit - at && [for (var i = at + 4; i < at + 8; i++) data[i]].every((c) => c >= 0x20);
}

Uint8List _mp4Box(String type, Uint8List content) {
  if (content.length + 8 > 0xFFFFFFFF) throw const FormatException('Caja MP4 demasiado grande');
  return _concat([_u32(content.length + 8), ascii.encode(type), content]);
}

/// Posiciones (dentro de [moov], que empieza en [at]) de cada desplazamiento
/// de las tablas stco (32 bits) y co64 (64 bits).
List<({int offset, bool wide})> _chunkEntries(Uint8List moov, int at) {
  final entries = <({int offset, bool wide})>[];
  void visit(int from, int to) {
    for (final b in _boxes(moov, from, to)) {
      final content = b.start + b.header;
      switch (b.type) {
        case 'stco' || 'co64':
          final wide = b.type == 'co64';
          if (content + 8 > b.end) throw const FormatException('Tabla de trozos truncada');
          final count = _uint32(moov, content + 4);
          if (content + 8 + count * (wide ? 8 : 4) != b.end) throw const FormatException('Tabla de trozos inválida');
          for (var i = 0; i < count; i++) {
            entries.add((offset: content + 8 + i * (wide ? 8 : 4), wide: wide));
          }
        case 'trak' || 'mdia' || 'minf' || 'stbl' || 'edts' || 'mvex':
          visit(content, b.end);
      }
    }
  }

  final box = _boxes(moov, at, moov.length).firstWhere((b) => b.type == 'moov');
  visit(box.start + box.header, box.end);
  return entries;
}

/// Comprueba que cada trozo de audio sigue en su lugar: los primeros bytes en
/// el desplazamiento viejo del archivo viejo y en el nuevo del archivo nuevo.
void _checkChunks(Uint8List before, int moovBefore, Uint8List after, int moovAfter) {
  final old = _chunkEntries(before, moovBefore);
  final now = _chunkEntries(after, moovAfter);
  if (old.length != now.length) throw const FormatException('Cambió la cantidad de trozos de audio');
  int read(Uint8List file, ({int offset, bool wide}) e) =>
      e.wide ? ByteData.sublistView(file).getUint64(e.offset) : _uint32(file, e.offset);
  for (var i = 0; i < old.length; i++) {
    final a = read(before, old[i]);
    final b = read(after, now[i]);
    final n = min(16, before.length - a);
    if (n <= 0 || b + n > after.length) throw const FormatException('Trozo de audio fuera del archivo');
    for (var k = 0; k < n; k++) {
      if (before[a + k] != after[b + k]) throw const FormatException('El audio quedaría desalineado');
    }
  }
}

// ---------- Comunes ----------

String _ascii(Uint8List b, int from, int to) => to <= b.length ? String.fromCharCodes(b, from, to) : '';

int _uint32(Uint8List b, int at) => ByteData.sublistView(b).getUint32(at);

Uint8List _u32(int value) => Uint8List(4)..buffer.asByteData().setUint32(0, value);

Uint8List _concat(List<Uint8List> parts) {
  final out = BytesBuilder(copy: false);
  for (final p in parts) {
    out.add(p);
  }
  return out.takeBytes();
}
