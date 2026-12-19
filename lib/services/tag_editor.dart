import 'dart:io';
import 'dart:isolate';
import 'dart:typed_data';

import 'package:audio_metadata_reader/audio_metadata_reader.dart';
import 'package:path_provider/path_provider.dart';
import 'package:permission_handler/permission_handler.dart';

import '../models/song.dart';
import 'cover_writer.dart';
import 'library_service.dart';

/// Datos nuevos de una canción. [cover] reemplaza la portada; [removeCover] la quita.
class TagEdit {
  const TagEdit({
    required this.title,
    required this.artist,
    required this.album,
    this.year,
    this.trackNumber,
    this.genres = const [],
    this.cover,
    this.removeCover = false,
  });

  final String title;
  final String artist;
  final String album;
  final int? year;
  final int? trackNumber;
  final List<String> genres;
  final Uint8List? cover;
  final bool removeCover;
}

/// Error con un mensaje para mostrar tal cual.
class TagEditException implements Exception {
  const TagEditException(this.message);
  final String message;

  @override
  String toString() => message;
}

enum AudioContainer { mp3, mp4, flac, wav, ogg, unknown }

/// Resultado de [TagEditor.inspect]: bytes de ID3v2 al inicio (0 si no hay) y formato del audio.
class AudioInfo {
  const AudioInfo(this.id3Length, this.container);
  final int id3Length;
  final AudioContainer container;
}

/// Escribe título, artista, álbum, año, pista, género y portada en el archivo.
class TagEditor {
  TagEditor._();

  /// Formatos que el paquete de etiquetas sabe escribir.
  static const editableExtensions = {'.mp3', '.m4a', '.flac', '.wav'};

  static bool canEdit(String path) {
    final dot = path.lastIndexOf('.');
    return dot > 0 && editableExtensions.contains(path.substring(dot).toLowerCase());
  }

  /// Los WAV no guardan portada: el paquete solo escribe su bloque de texto
  /// (LIST/INFO). Se decide por el contenido; si no se puede leer, por la extensión.
  static bool supportsCover(String path) {
    try {
      return inspect(File(path)).container != AudioContainer.wav;
    } on FileSystemException {
      return !path.toLowerCase().endsWith('.wav');
    }
  }

  /// Android 11+ solo deja modificar archivos de música ajenos con "acceso a
  /// todos los archivos"; en Android 10 o anterior basta el permiso de almacenamiento.
  static Future<bool> requestWriteAccess() async {
    if (!Platform.isAndroid) return true;
    final status = await Permission.manageExternalStorage.request();
    if (status.isGranted) return true;
    if (status.isRestricted) return Permission.storage.request().isGranted; // Android 10 o anterior.
    return false;
  }

  /// Tipo de imagen según sus primeros bytes (PNG o, si no, JPEG).
  static String imageMime(Uint8List bytes) => coverMime(bytes);

  /// Guarda [edit] en el archivo de [song] y devuelve la canción con los datos leídos de nuevo.
  static Future<Song> save(Song song, TagEdit edit, {String? tempDir}) async {
    final tmp = tempDir ?? (await getTemporaryDirectory()).path;
    return Isolate.run(() => saveSync(song, edit, tmp));
  }

  /// Versión síncrona de [save] (corre en otro isolate; también la usan las pruebas).
  static Song saveSync(Song song, TagEdit edit, String tempDir) {
    if (inspect(File(song.path)).container == AudioContainer.wav) _checkWav(edit);
    return _editCopy(song, tempDir, (copy) {
      _stripForeignId3(copy); // Por si una versión anterior le agregó un ID3 que no le corresponde.
      ensureTagBlock(copy);
      try {
        updateMetadata(copy, (m) {
          m.setTitle(edit.title.trim());
          m.setArtist(_orNull(edit.artist));
          m.setAlbum(_orNull(edit.album));
          m.setYear(edit.year == null ? null : DateTime(edit.year!));
          m.setTrackNumber(edit.trackNumber);
          m.setGenres(edit.genres);
          if (edit.cover != null) {
            m.setPictures([Picture(edit.cover!, imageMime(edit.cover!), PictureType.coverFront)]);
          } else if (edit.removeCover) {
            m.setPictures([]);
          }
        });
      } catch (_) {
        throw const TagEditException('No se pudieron escribir los datos en este archivo.');
      }
      // Un MP3 sin etiquetas no tiene dónde guardarlas: el paquete no escribe nada.
      final check = readMetadata(copy, getImage: false);
      if ((check.title ?? '').trim() != edit.title.trim()) {
        throw const TagEditException('Este archivo no tiene etiquetas que la app pueda modificar.');
      }
    });
  }

  /// Cambia solo la portada de [song] ([cover] null la quita). A diferencia de
  /// [save], no pasa por el paquete de etiquetas: letras, comentarios y demás
  /// datos del archivo quedan como estaban. Se usa para aplicarla a un álbum.
  static Future<Song> saveCover(Song song, Uint8List? cover, {String? tempDir}) async {
    final tmp = tempDir ?? (await getTemporaryDirectory()).path;
    return Isolate.run(() => saveCoverSync(song, cover, tmp));
  }

  /// Versión síncrona de [saveCover]. La copia se lee de nuevo antes de
  /// reemplazar el original: debe tener la portada nueva y todo lo demás igual.
  /// Un ID3 que una versión anterior agregó a un FLAC o M4A no se quita (como
  /// en [save]): ahí están los datos que muestra la app, y la portada va ahí.
  static Song saveCoverSync(Song song, Uint8List? cover, String tempDir) {
    if (inspect(File(song.path)).container == AudioContainer.wav) {
      throw const TagEditException('Los archivos WAV no guardan portada.');
    }
    return _editCopy(song, tempDir, (copy) {
      ensureTagBlock(copy); // Un MP3 sin etiqueta recibe una vacía donde poner la portada.
      final before = _unchangedByCover(readMetadata(copy, getImage: false));
      try {
        copy.writeAsBytesSync(replaceCover(copy.readAsBytesSync(), cover), flush: true);
      } on FormatException {
        throw const TagEditException('Este archivo no permite cambiar la portada.');
      }
      final after = readMetadata(copy, getImage: true);
      final pictures = after.pictures;
      final saved = cover == null ? pictures.isEmpty : pictures.length == 1 && _sameBytes(pictures.single.bytes, cover);
      if (!saved || _unchangedByCover(after) != before) {
        throw const TagEditException('No se pudo guardar la portada en este archivo.');
      }
    });
  }

  /// Datos que cambiar la portada no debe tocar.
  static Object _unchangedByCover(AudioMetadata m) => (
        m.title,
        m.artist,
        m.album,
        m.albumArtist,
        m.year,
        m.trackNumber,
        m.trackTotal,
        m.discNumber,
        m.totalDisc,
        m.genres.join('\u0000'),
        m.lyrics,
        m.duration,
      );

  static bool _sameBytes(List<int> a, List<int> b) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }

  /// Edita una copia de [song] con [edit], que también la comprueba, y solo
  /// entonces reemplaza el original: si el formato no se puede escribir o algo
  /// falla, el archivo queda intacto. Devuelve la canción leída de nuevo.
  static Song _editCopy(Song song, String tempDir, void Function(File copy) edit) {
    final original = File(song.path);
    final ext = song.path.substring(song.path.lastIndexOf('.'));
    final copy = File('$tempDir/tag_edit_${DateTime.now().microsecondsSinceEpoch}$ext');
    try {
      original.copySync(copy.path);
      edit(copy);
      try {
        _replaceFile(copy, original);
      } on FileSystemException {
        throw const TagEditException('Android no permitió modificar el archivo.');
      }
    } finally {
      if (copy.existsSync()) copy.deleteSync();
    }
    final stat = original.statSync();
    return LibraryService.readSong(original, stat.modified.millisecondsSinceEpoch, stat.size)
        .copyWith(addedMs: song.addedMs);
  }

  /// Pone el contenido de [source] en [target] sin dejarlo nunca a medias (por
  /// ejemplo, si se llena el almacenamiento): se copia junto al original con
  /// un nombre oculto y se renombra encima. Si la carpeta no deja crear
  /// archivos, se copia directo sobre el original.
  static void _replaceFile(File source, File target) {
    final dir = target.parent.path;
    final staged = File('$dir/.${target.path.substring(dir.length + 1)}.tagedit');
    try {
      source.copySync(staged.path);
      staged.renameSync(target.path);
      return;
    } on FileSystemException {
      try {
        if (staged.existsSync()) staged.deleteSync();
      } on FileSystemException {
        // Queda un archivo oculto de sobra; el escaneo no lo toma por canción.
      }
    }
    source.copySync(target.path);
  }

  /// Las etiquetas de WAV solo guardan texto ASCII (sin acentos, ñ ni emojis) y no tienen portada.
  static void _checkWav(TagEdit edit) {
    // Sin este aviso la portada se perdería y aun así se mostraría "Datos guardados".
    if (edit.cover != null || edit.removeCover) {
      throw const TagEditException('Los archivos WAV no guardan portada.');
    }
    final text = [edit.title, edit.artist, edit.album, ...edit.genres].join();
    if (text.codeUnits.any((c) => c > 127)) {
      throw const TagEditException('Los archivos WAV no admiten acentos, ñ ni símbolos especiales en sus datos.');
    }
  }

  static String? _orNull(String s) => s.trim().isEmpty ? null : s.trim();

  /// Formato real del archivo según su contenido (la extensión puede mentir:
  /// hay descargas M4A con nombre ".mp3") y tamaño de la etiqueta ID3v2 inicial.
  static AudioInfo inspect(File file) {
    final raf = file.openSync();
    try {
      final head = raf.readSync(10);
      var id3 = 0;
      if (head.length == 10 && head[0] == 0x49 && head[1] == 0x44 && head[2] == 0x33) {
        final size = (head[6] << 21) | (head[7] << 14) | (head[8] << 7) | head[9];
        id3 = 10 + size + ((head[5] & 0x10) != 0 ? 10 : 0); // El pie de página ocupa 10 bytes más.
      }
      raf.setPositionSync(id3);
      return AudioInfo(id3, containerOf(raf.readSync(12)));
    } finally {
      raf.closeSync();
    }
  }

  /// Formato a partir de los primeros bytes del audio (tras cualquier ID3).
  static AudioContainer containerOf(List<int> b) {
    String text(int from, int to) => b.length >= to ? String.fromCharCodes(b.sublist(from, to)) : '';
    if (text(4, 8) == 'ftyp') return AudioContainer.mp4;
    if (text(0, 4) == 'fLaC') return AudioContainer.flac;
    if (text(0, 4) == 'RIFF' && text(8, 12) == 'WAVE') return AudioContainer.wav;
    if (text(0, 4) == 'OggS') return AudioContainer.ogg;
    if (b.length >= 2 && b[0] == 0xFF && (b[1] & 0xE0) == 0xE0) return AudioContainer.mp3;
    return AudioContainer.unknown;
  }

  /// Una etiqueta ID3 delante de un MP4, FLAC, WAV u OGG impide que Android lo reproduzca.
  static bool _hasForeignId3(AudioInfo info) =>
      info.id3Length > 0 &&
      const {AudioContainer.mp4, AudioContainer.flac, AudioContainer.wav, AudioContainer.ogg}.contains(info.container);

  static bool _stripForeignId3(File file) {
    final info = inspect(file);
    if (!_hasForeignId3(info)) return false;
    final bytes = file.readAsBytesSync();
    file.writeAsBytesSync(Uint8List.sublistView(bytes, info.id3Length), flush: true);
    return true;
  }

  /// Arregla un archivo al que una versión anterior de la app le agregó una
  /// etiqueta ID3 sin ser MP3: la quita y pasa sus datos al formato correcto.
  /// Devuelve true si hubo algo que reparar y se reparó.
  static Future<bool> repair(String path) async {
    final tmp = (await getTemporaryDirectory()).path;
    return Isolate.run(() => repairSync(path, tmp));
  }

  static bool repairSync(String path, String tempDir) {
    final original = File(path);
    try {
      if (!_hasForeignId3(inspect(original))) return false;
    } on FileSystemException {
      return false;
    }
    final ext = path.substring(path.lastIndexOf('.'));
    final copy = File('$tempDir/tag_repair_${DateTime.now().microsecondsSinceEpoch}$ext');
    try {
      final edited = readMetadata(original, getImage: true); // Lee lo que se guardó en el ID3.
      original.copySync(copy.path);
      _stripForeignId3(copy);
      ensureTagBlock(copy); // Un WAV necesita su bloque LIST para recibir los datos.
      final container = inspect(copy).container;
      try {
        updateMetadata(copy, (m) {
          if ((edited.title ?? '').trim().isNotEmpty) m.setTitle(edited.title!.trim());
          if (edited.artist != null) m.setArtist(edited.artist);
          if (edited.album != null) m.setAlbum(edited.album);
          if (edited.year != null) m.setYear(edited.year);
          if (edited.trackNumber != null) m.setTrackNumber(edited.trackNumber);
          if (edited.genres.isNotEmpty) m.setGenres(edited.genres);
          if (edited.pictures.isNotEmpty) m.setPictures(edited.pictures);
        });
      } catch (_) {
        // Sin los datos editados, pero al menos se vuelve a poder reproducir.
        original.copySync(copy.path);
        _stripForeignId3(copy);
      }
      final check = inspect(copy);
      if (check.id3Length != 0 || check.container != container) {
        // Si el paquete no pudo escribir, se queda con la copia solo limpia.
        original.copySync(copy.path);
        _stripForeignId3(copy);
      }
      _replaceFile(copy, original);
      return true;
    } catch (_) {
      return false;
    } finally {
      if (copy.existsSync()) copy.deleteSync();
    }
  }

  /// El paquete solo modifica etiquetas que ya existen. A un MP3 sin
  /// cabecera ID3v2 o a un WAV sin bloque LIST/INFO se le agrega uno vacío.
  /// El formato se decide por el contenido, nunca por la extensión.
  static void ensureTagBlock(File file) {
    final info = inspect(file);
    final looksMp3 = info.container == AudioContainer.mp3 ||
        (info.container == AudioContainer.unknown && file.path.toLowerCase().endsWith('.mp3'));
    if (info.id3Length == 0 && looksMp3) {
      // Cabecera ID3v2.4 sin marcos: "ID3", versión 4.0, sin flags, tamaño 0.
      const empty = [0x49, 0x44, 0x33, 4, 0, 0, 0, 0, 0, 0];
      file.writeAsBytesSync([...empty, ...file.readAsBytesSync()], flush: true);
    } else if (info.id3Length == 0 && info.container == AudioContainer.wav) {
      final bytes = file.readAsBytesSync();
      if (bytes.length < 12 || _hasRiffChunk(bytes, 'LIST')) return;
      // Bloque LIST de tipo INFO vacío; se actualiza el tamaño total del RIFF.
      final out = Uint8List(bytes.length + 12)
        ..setAll(0, bytes)
        ..setAll(bytes.length, [...'LIST'.codeUnits, 4, 0, 0, 0, ...'INFO'.codeUnits]);
      ByteData.sublistView(out).setUint32(4, out.length - 8, Endian.little);
      file.writeAsBytesSync(out, flush: true);
    }
  }

  static bool _hasRiffChunk(Uint8List bytes, String id) {
    final data = ByteData.sublistView(bytes);
    var offset = 12; // Tras "RIFF", tamaño y "WAVE".
    while (offset + 8 <= bytes.length) {
      if (String.fromCharCodes(bytes, offset, offset + 4) == id) return true;
      final size = data.getUint32(offset + 4, Endian.little);
      offset += 8 + size + (size.isOdd ? 1 : 0);
    }
    return false;
  }
}
