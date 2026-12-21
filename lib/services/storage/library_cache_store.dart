import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';

import '../../models/music_artist.dart';
import '../../models/music_playlist.dart';
import '../../models/music_track.dart';
import '../youtube_music/youtube_music_service.dart';

/// La biblioteca de una cuenta tal como quedó en la última sincronización.
class LibrarySnapshot {
  const LibrarySnapshot({
    this.channel,
    this.playlists = const [],
    this.subscriptions = const [],
    this.lastSyncedAt,
  });

  final OwnChannel? channel;

  /// Listas propias, en el orden que entrega YouTube.
  final List<MusicPlaylist> playlists;
  final List<MusicArtist> subscriptions;

  /// Última sincronización completa (sin errores).
  final DateTime? lastSyncedAt;

  static const empty = LibrarySnapshot();

  bool get isEmpty => playlists.isEmpty && subscriptions.isEmpty && channel?.likesPlaylistId == null;

  /// La lista "Me gusta" como una lista más, si la cuenta la tiene.
  MusicPlaylist? get likedPlaylist {
    final id = channel?.likesPlaylistId;
    return id == null ? null : MusicPlaylist(playlistId: id, title: 'Me gusta', kind: PlaylistKind.liked);
  }

  Map<String, Object?> toJson() => {
        'v': LibraryCacheStore.version,
        if (channel != null) 'channel': channel!.toJson(),
        'playlists': [for (final p in playlists) p.toJson()],
        'subscriptions': [for (final s in subscriptions) s.toJson()],
        if (lastSyncedAt != null) 'syncedAt': lastSyncedAt!.millisecondsSinceEpoch,
      };

  factory LibrarySnapshot.fromJson(Map<String, dynamic> j) => LibrarySnapshot(
        channel: j['channel'] == null ? null : OwnChannel.fromJson(j['channel'] as Map<String, dynamic>),
        playlists: [
          for (final p in j['playlists'] as List? ?? const []) MusicPlaylist.fromJson(p as Map<String, dynamic>)
        ],
        subscriptions: [
          for (final s in j['subscriptions'] as List? ?? const []) MusicArtist.fromJson(s as Map<String, dynamic>),
        ],
        lastSyncedAt: j['syncedAt'] == null ? null : DateTime.fromMillisecondsSinceEpoch(j['syncedAt'] as int),
      );
}

/// Canciones guardadas de una lista y cuándo se descargaron.
class CachedTracks {
  const CachedTracks(this.tracks, this.syncedAt);

  final List<MusicTrack> tracks;
  final DateTime syncedAt;

  Map<String, Object?> toJson() => {
        'v': LibraryCacheStore.version,
        'syncedAt': syncedAt.millisecondsSinceEpoch,
        'tracks': [for (final t in tracks) t.toJson()],
      };

  factory CachedTracks.fromJson(Map<String, dynamic> j) => CachedTracks(
        [for (final t in j['tracks'] as List? ?? const []) MusicTrack.fromJson(t as Map<String, dynamic>)],
        DateTime.fromMillisecondsSinceEpoch(j['syncedAt'] as int? ?? 0),
      );
}

/// Archivos de caché de una cuenta, cada una en su propia carpeta:
///
///     youtube/<cuenta>/library.json          listas, suscripciones, canal
///     youtube/<cuenta>/tracks/<lista>.json   canciones de cada lista
///     youtube/<cuenta>/history.json          reproducido recientemente
///
/// Una cuenta nunca lee la carpeta de otra. Las escrituras reemplazan el
/// archivo de una vez: si la app se cierra a mitad, queda la versión anterior.
class LibraryCacheStore {
  LibraryCacheStore(String accountId, {Future<Directory> Function()? root})
      : accountKey = safeName(accountId),
        _root = root ?? _defaultRoot;

  static const version = 1;

  /// Nombre de la carpeta de la cuenta.
  final String accountKey;
  final Future<Directory> Function() _root;

  static Future<Directory> _defaultRoot() async =>
      Directory('${(await getApplicationSupportDirectory()).path}/youtube');

  Future<Directory> _dir() async => Directory('${(await _root()).path}/$accountKey');

  Future<File> _file(String name) async => File('${(await _dir()).path}/$name');

  Future<LibrarySnapshot?> loadLibrary() async {
    final json = await _read(await _file('library.json'));
    return json == null ? null : LibrarySnapshot.fromJson(json);
  }

  Future<void> saveLibrary(LibrarySnapshot snapshot) async => _write(await _file('library.json'), snapshot.toJson());

  Future<CachedTracks?> loadTracks(String playlistId) async {
    final json = await _read(await _file('tracks/${safeName(playlistId)}.json'));
    return json == null ? null : CachedTracks.fromJson(json);
  }

  Future<void> saveTracks(String playlistId, CachedTracks tracks) async =>
      _write(await _file('tracks/${safeName(playlistId)}.json'), tracks.toJson());

  /// Borra las canciones guardadas de las listas que ya no están en la cuenta.
  Future<void> deleteTracks(Iterable<String> playlistIds) async {
    for (final id in playlistIds) {
      try {
        final file = await _file('tracks/${safeName(id)}.json');
        if (await file.exists()) await file.delete();
      } catch (e) {
        debugPrint('No se pudo borrar la caché de una lista: $e');
      }
    }
  }

  Future<List<MusicTrack>> loadHistory() async {
    final json = await _read(await _file('history.json'));
    return [for (final t in json?['tracks'] as List? ?? const []) MusicTrack.fromJson(t as Map<String, dynamic>)];
  }

  Future<void> saveHistory(List<MusicTrack> tracks) async => _write(await _file('history.json'), {
        'v': version,
        'tracks': [for (final t in tracks) t.toJson()],
      });

  /// Borra todo lo guardado de la cuenta.
  Future<void> clear() async {
    final dir = await _dir();
    if (await dir.exists()) await dir.delete(recursive: true);
  }

  static Future<Map<String, dynamic>?> _read(File file) async {
    try {
      if (!await file.exists()) return null;
      final json = jsonDecode(await file.readAsString()) as Map<String, dynamic>;
      // Una caché de otra versión se ignora: la próxima sincronización la rehace.
      return json['v'] == version ? json : null;
    } catch (e) {
      debugPrint('Caché ilegible (${file.uri.pathSegments.last}): $e');
      return null;
    }
  }

  /// Escrituras en curso, en fila: dos guardados seguidos del mismo archivo
  /// nunca se pisan (cada uno usa el mismo archivo temporal).
  Future<void> _writes = Future.value();

  Future<void> _write(File file, Map<String, Object?> json) {
    final data = jsonEncode(json);
    final done = _writes.then((_) async {
      await file.parent.create(recursive: true);
      final tmp = File('${file.path}.tmp');
      await tmp.writeAsString(data, flush: true);
      await tmp.rename(file.path);
    });
    // La fila sigue aunque falle una escritura; el error lo recibe quien la pidió.
    _writes = done.catchError((Object _) {});
    return done;
  }

  /// Solo letras, números, guion y guion bajo: un identificador nunca sale de su carpeta.
  static String safeName(String id) => id.replaceAll(RegExp(r'[^A-Za-z0-9_-]'), '_');
}
