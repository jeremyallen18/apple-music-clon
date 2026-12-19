import 'dart:convert';
import 'dart:io';
import 'dart:isolate';

import 'package:audio_metadata_reader/audio_metadata_reader.dart';
import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';

import '../models/lyrics.dart';
import 'online_lyrics.dart';

/// Busca la letra de una canción:
/// 1. la importada de internet desde la app (el usuario la eligió a propósito);
/// 2. un archivo .lrc con el mismo nombre junto a la canción;
/// 3. la letra guardada en las etiquetas del archivo.
/// Entre 2 y 3 se prefiere la versión sincronizada.
class LyricsService {
  LyricsService._();

  static final _cache = <String, Future<Lyrics?>>{};

  /// Carpeta privada de la app con las letras importadas. Se puede cambiar en pruebas.
  static Future<Directory> Function() importDir = _defaultImportDir;

  static Future<Directory> _defaultImportDir() async =>
      Directory('${(await getApplicationSupportDirectory()).path}/lyrics');

  static Future<Lyrics?> load(String path) {
    final cached = _cache[path];
    if (cached != null) return cached;
    if (_cache.length > 30) _cache.remove(_cache.keys.first);
    final future = _cache[path] = _read(path);
    // Si falla, no se guarda el error: la próxima vez se intenta de nuevo.
    future.then<void>((_) {}, onError: (Object _) {
      if (identical(_cache[path], future)) _cache.remove(path);
    });
    return future;
  }

  /// Aparte de [load]: el closure que va al otro isolate no debe llevarse
  /// variables de allí (como el Future de la caché), que no se pueden enviar.
  static Future<Lyrics?> _read(String path) async {
    final imported = (await _importedFile(path)).path;
    return Isolate.run(() => loadSync(path, imported));
  }

  /// Olvida la letra guardada en memoria de [path] para volver a leerla.
  static void forget(String path) {
    _cache.remove(path);
    changes.value++;
  }

  /// Sube cada vez que cambia la letra de alguna canción (importada o quitada).
  static final changes = ValueNotifier<int>(0);

  /// Guarda una letra de internet para [path]. No modifica la canción ni su carpeta.
  static Future<void> saveImported(String path, String text) async {
    final file = await _importedFile(path);
    await file.parent.create(recursive: true);
    await file.writeAsString(text, flush: true);
    forget(path);
  }

  static Future<bool> hasImported(String path) async => (await _importedFile(path)).exists();

  static Future<void> removeImported(String path) async {
    final file = await _importedFile(path);
    if (await file.exists()) await file.delete();
    forget(path);
  }

  static Future<File> _importedFile(String path) async => File('${(await importDir()).path}/${_hash(path)}.lrc');

  /// FNV-1a de 64 bits en hexadecimal: un nombre de archivo estable por canción.
  static String _hash(String s) {
    var h = 0xcbf29ce484222325;
    for (final b in utf8.encode(s)) {
      h ^= b;
      h = (h * 0x100000001b3) & 0xFFFFFFFFFFFFFFFF;
    }
    return h.toUnsigned(64).toRadixString(16);
  }

  static Lyrics? loadSync(String path, String importedPath) {
    final imported = _readText(File(importedPath));
    if (imported != null) {
      final lyrics = parseLyrics(imported, source: OnlineLyrics.source);
      if (lyrics != null) return lyrics;
    }

    final fromLrc = _readLrc(path);
    if (fromLrc != null && fromLrc.isSynced) return fromLrc;

    Lyrics? embedded;
    try {
      final raw = readMetadata(File(path), getImage: false).lyrics;
      if (raw != null) embedded = parseLyrics(raw, source: 'etiquetas del archivo');
    } catch (_) {
      // Sin etiquetas legibles.
    }
    if (embedded != null && embedded.isSynced) return embedded;
    return fromLrc ?? embedded;
  }

  static Lyrics? _readLrc(String audioPath) {
    final dot = audioPath.lastIndexOf('.');
    if (dot < 0) return null;
    final base = audioPath.substring(0, dot);
    for (final ext in const ['.lrc', '.LRC', '.Lrc']) {
      final text = _readText(File('$base$ext'));
      if (text != null) return parseLyrics(text, source: 'archivo .lrc');
    }
    return null;
  }

  static String? _readText(File file) {
    try {
      if (!file.existsSync()) return null;
      final bytes = file.readAsBytesSync();
      // La mayoría son UTF-8; los viejos suelen venir en Latin-1.
      try {
        return utf8.decode(bytes);
      } on FormatException {
        return latin1.decode(bytes);
      }
    } catch (_) {
      return null;
    }
  }
}
