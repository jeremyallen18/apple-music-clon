import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:isolate';
import 'dart:typed_data';

import 'package:audio_metadata_reader/audio_metadata_reader.dart';
import 'package:path_provider/path_provider.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../utils/format.dart';
import '../models/song.dart';

/// Permisos, carpetas de música, escaneo de archivos y lectura de portadas.
class LibraryService {
  LibraryService._();

  static const _foldersKey = 'music_folders';

  static const defaultFolders = [
    '/storage/emulated/0/Music',
    '/storage/emulated/0/Download',
  ];

  static const audioExtensions = {
    '.mp3',
    '.m4a',
    '.aac',
    '.flac',
    '.wav',
    '.ogg',
    '.opus',
  };

  /// Pide acceso a los archivos de audio. Android 13+ usa READ_MEDIA_AUDIO;
  /// versiones anteriores usan el permiso de almacenamiento.
  static Future<bool> requestPermission() async {
    if (!Platform.isAndroid) return true;
    if (await Permission.audio.request().isGranted) return true;
    return Permission.storage.request().isGranted;
  }

  static Future<List<String>> getFolders() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getStringList(_foldersKey) ?? List.of(defaultFolders);
  }

  static Future<void> saveFolders(List<String> folders) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setStringList(_foldersKey, folders);
  }

  // ---------- Biblioteca guardada ----------

  // v2: agrega géneros y fecha de alta; una caché v1 provoca un escaneo completo.
  static const _cacheVersion = 2;

  static Future<File> _cacheFile() async => File('${(await getApplicationSupportDirectory()).path}/library_cache.json');

  /// Biblioteca del último escaneo, o lista vacía si no hay o está dañada.
  static Future<List<Song>> loadCache() async {
    final file = await _cacheFile();
    return Isolate.run(() {
      try {
        if (!file.existsSync()) return <Song>[];
        final data = jsonDecode(file.readAsStringSync()) as Map<String, dynamic>;
        if (data['version'] != _cacheVersion) return <Song>[];
        return [
          for (final j in data['songs'] as List) Song.fromJson(j as Map<String, dynamic>),
        ];
      } catch (_) {
        return <Song>[];
      }
    });
  }

  static Future<void> saveCache(List<Song> songs) async {
    final file = await _cacheFile();
    final list = List<Song>.of(songs);
    await Isolate.run(() {
      final tmp = File('${file.path}.tmp');
      tmp.writeAsStringSync(jsonEncode({
        'version': _cacheVersion,
        'songs': [for (final s in list) s.toJson()],
      }));
      tmp.renameSync(file.path); // Reemplazo atómico: nunca queda a medias.
    });
  }

  // ---------- Escaneo ----------

  /// Busca archivos de audio en las carpetas (recursivo). Reutiliza los datos
  /// de [previous] si el archivo no cambió; solo lee los nuevos o modificados.
  /// Devuelve las canciones y si algo cambió respecto a [previous].
  /// Corre en otro isolate para no congelar la interfaz.
  static Future<(List<Song>, bool)> scan(List<String> folders, {List<Song> previous = const []}) {
    final roots = List<String>.of(folders);
    final known = {for (final s in previous) s.path: s};
    return Isolate.run(() => _scanSync(roots, known));
  }

  static (List<Song>, bool) _scanSync(List<String> roots, Map<String, Song> known) {
    final seen = <String>{};
    final songs = <Song>[];
    var changed = false;

    void visit(Directory dir) {
      List<FileSystemEntity> entries;
      try {
        entries = dir.listSync(followLinks: false);
      } catch (_) {
        return; // Carpeta sin acceso: se ignora.
      }
      for (final e in entries) {
        final name = _fileName(e.path);
        if (name.startsWith('.')) continue;
        if (e is Directory) {
          visit(e);
        } else if (e is File && _isAudio(name) && seen.add(e.path)) {
          final FileStat stat;
          try {
            stat = e.statSync();
          } catch (_) {
            continue;
          }
          final modified = stat.modified.millisecondsSinceEpoch;
          final prev = known[e.path];
          if (prev != null && prev.modifiedMs == modified && prev.size == stat.size) {
            songs.add(prev);
          } else {
            final song = readSong(e, modified, stat.size);
            // Un archivo modificado conserva su fecha de alta original.
            songs.add(prev == null ? song : song.copyWith(addedMs: prev.addedMs));
            changed = true;
          }
        }
      }
    }

    for (final root in roots) {
      final dir = Directory(root);
      if (dir.existsSync()) visit(dir);
    }
    // También cambió si se borraron archivos.
    if (songs.length != known.length) changed = true;
    songs.sort((a, b) => sortKey(a.title).compareTo(sortKey(b.title)));
    return (songs, changed);
  }

  /// Último segmento de la ruta, con cualquier separador.
  static String _fileName(String path) {
    final a = path.lastIndexOf('/'), b = path.lastIndexOf(r'\');
    return path.substring((a > b ? a : b) + 1);
  }

  static bool _isAudio(String name) {
    final dot = name.lastIndexOf('.');
    return dot > 0 && audioExtensions.contains(name.substring(dot).toLowerCase());
  }

  /// Lee las etiquetas de [file]. Si no tiene, usa el nombre del archivo.
  static Song readSong(File file, int modifiedMs, int size) {
    final name = _fileName(file.path);
    final baseName = name.substring(0, name.lastIndexOf('.'));
    String? title, artist, album, albumArtist;
    Duration? duration;
    int? track, disc, year;
    var genres = const <String>[];
    try {
      final meta = readMetadata(file, getImage: false);
      title = meta.title;
      artist = meta.artist;
      album = meta.album;
      duration = meta.duration;
      albumArtist = meta.albumArtist;
      track = meta.trackNumber;
      disc = meta.discNumber;
      year = meta.year?.year;
      genres = _cleanGenres(meta.genres);
    } catch (_) {
      // Formato sin etiquetas legibles: se usa el nombre del archivo.
    }
    return Song(
      path: file.path,
      title: _orElse(title, baseName),
      artist: _orElse(artist, kUnknownArtist),
      album: _orElse(album, kUnknownAlbum),
      albumArtist: (albumArtist == null || albumArtist.trim().isEmpty) ? null : albumArtist.trim(),
      duration: duration,
      trackNumber: track,
      discNumber: disc,
      year: year,
      modifiedMs: modifiedMs,
      size: size,
      genres: genres,
    );
  }

  /// Quita vacíos y duplicados, y separa "Rock; Pop" o "Rock/Pop".
  static List<String> _cleanGenres(List<String> raw) {
    final out = <String>[];
    final seen = <String>{};
    for (final g in raw.expand((g) => g.split(RegExp(r'[;/\\|]')))) {
      final name = g.trim();
      if (name.isNotEmpty && seen.add(name.toLowerCase())) out.add(name);
    }
    return out;
  }

  static String _orElse(String? value, String fallback) =>
      (value == null || value.trim().isEmpty) ? fallback : value.trim();

  // Caché LRU de portadas acotada por bytes (una portada incrustada puede pesar
  // varios MB) y por cantidad, para no acumular imágenes en memoria.
  static final _artworkCache = <String, Future<Uint8List?>>{};
  static final _artworkSizes = <String, int>{};
  static int _artworkBytes = 0;
  static const _artworkCacheMaxEntries = 150;
  static const _artworkCacheMaxBytes = 24 * 1024 * 1024;

  // Lecturas de portadas en curso: pocas a la vez para no lanzar un isolate por
  // cada fila al desplazar una lista rápido. Las últimas pedidas (las que se
  // ven en pantalla) se atienden primero.
  static const _maxConcurrentReads = 3;
  static int _activeReads = 0;
  static final _pendingReads = <(String, Completer<Uint8List?>)>[];

  static final _artworkChanges = StreamController<String>.broadcast();

  /// Rutas cuya portada cambió (al editar sus datos), para volver a mostrarla.
  static Stream<String> get artworkChanges => _artworkChanges.stream;

  /// Olvida la portada guardada de [path] y avisa a quien la muestre.
  static void artworkUpdated(String path) {
    _forgetArtwork(path);
    _artworkChanges.add(path);
  }

  /// Libera las portadas guardadas en memoria (por ejemplo, si Android avisa
  /// que queda poca memoria). Se vuelven a leer del archivo cuando hagan falta.
  static void clearArtworkCache() {
    _artworkCache.clear();
    _artworkSizes.clear();
    _artworkBytes = 0;
  }

  static void _forgetArtwork(String path) {
    _artworkCache.remove(path);
    _artworkBytes -= _artworkSizes.remove(path) ?? 0;
  }

  /// Quita las portadas usadas hace más tiempo hasta volver al límite.
  static void _trimArtworkCache() {
    while (_artworkCache.length > 1 &&
        (_artworkCache.length > _artworkCacheMaxEntries || _artworkBytes > _artworkCacheMaxBytes)) {
      _forgetArtwork(_artworkCache.keys.first);
    }
  }

  /// Portada incrustada en el archivo, o null si no tiene.
  static Future<Uint8List?> artwork(String path) {
    final cached = _artworkCache.remove(path);
    if (cached != null) return _artworkCache[path] = cached; // Mueve al final (LRU).

    final completer = Completer<Uint8List?>();
    final future = completer.future;
    _artworkCache[path] = future;
    _artworkSizes[path] = 0;
    _trimArtworkCache();
    future.then((bytes) {
      // Solo se cuenta si sigue en la caché (no se olvidó mientras se leía).
      if (bytes != null && identical(_artworkCache[path], future)) {
        _artworkSizes[path] = bytes.length;
        _artworkBytes += bytes.length;
        _trimArtworkCache();
      }
    });
    _pendingReads.add((path, completer));
    _pumpReads();
    return future;
  }

  static void _pumpReads() {
    while (_activeReads < _maxConcurrentReads && _pendingReads.isNotEmpty) {
      final (path, completer) = _pendingReads.removeLast();
      _activeReads++;
      _readArtwork(path).then(completer.complete).whenComplete(() {
        _activeReads--;
        _pumpReads();
      });
    }
  }

  static Future<Uint8List?> _readArtwork(String path) async {
    try {
      return await Isolate.run(() {
        final meta = readMetadata(File(path), getImage: true);
        return meta.pictures.isEmpty ? null : meta.pictures.first.bytes;
      });
    } catch (_) {
      return null;
    }
  }
}
