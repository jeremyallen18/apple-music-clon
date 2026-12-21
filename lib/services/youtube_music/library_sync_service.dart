import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../models/music_artist.dart';
import '../../models/music_playlist.dart';
import '../../models/music_track.dart';
import '../app_error.dart';
import '../storage/library_cache_store.dart';
import 'youtube_music_service.dart';

/// Resultado de una sincronización, para el aviso en pantalla.
enum SyncOutcome { updated, partial, failed }

/// Estado de las canciones de una lista en pantalla.
class TracksState {
  const TracksState({this.cached, this.loading = false, this.error});

  /// Lo último que se descargó (de la caché o de esta sesión).
  final CachedTracks? cached;
  final bool loading;
  final AppError? error;
}

/// Biblioteca de YouTube de la cuenta abierta: la muestra desde la caché al
/// instante y la actualiza con YouTube.
///
/// Sincronizar:
/// 1. Se piden canal, listas, suscripciones y "Me gusta".
/// 2. Lo que llega reemplaza a lo guardado por identificador: lo nuevo se
///    agrega, lo cambiado se actualiza y lo que ya no está se quita (con sus
///    canciones guardadas). Nunca se agrega dos veces lo mismo.
/// 3. Si una parte falla, se conserva lo guardado de esa parte. Si falla todo,
///    la caché queda como estaba.
/// 4. La caché se escribe al final de una vez: una sincronización cortada no la daña.
class LibrarySyncService extends ChangeNotifier {
  LibrarySyncService(this._music, {LibraryCacheStore Function(String accountId)? storeFor, DateTime Function()? clock})
      : _storeFor = storeFor ?? LibraryCacheStore.new,
        _clock = clock ?? DateTime.now;

  final YouTubeMusicService _music;
  final LibraryCacheStore Function(String accountId) _storeFor;
  final DateTime Function() _clock;

  /// Pasado este tiempo, abrir la cuenta sincroniza por su cuenta.
  static const staleAfter = Duration(hours: 6);

  /// Canciones recientes que se recuerdan.
  static const historyLimit = 30;

  LibraryCacheStore? _store;
  String? _accountId;

  String? get accountId => _accountId;

  LibrarySnapshot get library => _library;
  LibrarySnapshot _library = LibrarySnapshot.empty;

  /// Ya se leyó la caché de la cuenta (aunque esté vacía).
  bool get loaded => _loaded;
  bool _loaded = false;

  bool get syncing => _syncing != null;
  Future<SyncOutcome>? _syncing;

  /// Error de la última sincronización (null si salió bien).
  AppError? get syncError => _syncError;
  AppError? _syncError;

  List<MusicTrack> get recentTracks => List.unmodifiable(_history);
  List<MusicTrack> _history = [];

  final Map<String, TracksState> _tracks = {};

  // ---------- Cuenta ----------

  /// Carga la caché de [accountId] y, si es vieja o no hay, sincroniza.
  Future<void> openAccount(String accountId) async {
    if (_accountId == accountId && _loaded) return;
    closeAccount();
    _accountId = accountId;
    final store = _store = _storeFor(accountId);
    final cached = await store.loadLibrary();
    final history = await store.loadHistory();
    if (_accountId != accountId) return; // Se cerró mientras se leía.
    // "Me gusta" se muestra en Inicio: sus canciones guardadas se leen ya.
    final likesId = cached?.channel?.likesPlaylistId;
    final liked = likesId == null ? null : await store.loadTracks(likesId);
    if (_accountId != accountId) return;
    _library = cached ?? LibrarySnapshot.empty;
    _history = history;
    if (liked != null) _tracks[likesId!] = TracksState(cached: liked);
    _loaded = true;
    notifyListeners();
    final last = _library.lastSyncedAt;
    if (last == null || _clock().difference(last) > staleAfter) unawaited(sync());
  }

  /// Olvida la cuenta en memoria (al cerrar sesión). Los archivos quedan.
  void closeAccount() {
    _accountId = null;
    _store = null;
    _library = LibrarySnapshot.empty;
    _history = [];
    _tracks.clear();
    _syncError = null;
    _loaded = false;
    notifyListeners();
  }

  /// Borra los archivos guardados de [accountId].
  Future<void> deleteAccountData(String accountId) async {
    if (_accountId == accountId) closeAccount();
    await _storeFor(accountId).clear();
  }

  // ---------- Sincronización ----------

  /// Sincroniza la biblioteca. Si ya hay una en curso, espera esa.
  Future<SyncOutcome> sync() {
    final store = _store;
    if (store == null) return Future.value(SyncOutcome.failed);
    return _syncing ??= _sync(store).whenComplete(() {
      _syncing = null;
      notifyListeners();
    });
  }

  Future<SyncOutcome> _sync(LibraryCacheStore store) async {
    final account = _accountId;
    _syncError = null;
    notifyListeners();

    final errors = <AppError>[];
    Future<T?> attempt<T>(Future<T> Function() request) async {
      try {
        return await request();
      } catch (e) {
        errors.add(AppError.from(e));
        return null;
      }
    }

    // El canal primero: sin sesión válida no tiene sentido seguir.
    final channelResult = await attempt(_music.ownChannel);
    if (errors.any((e) => e.requiresSignIn)) return _fail(errors.first);
    final channelOk = errors.isEmpty;
    final playlists = await attempt(_music.ownPlaylists);
    final subscriptions = await attempt(_music.subscriptions);
    final channel = channelOk ? channelResult : _library.channel;
    final likesId = channel?.likesPlaylistId;
    final liked = likesId == null ? const <MusicTrack>[] : await attempt(() => _music.playlistTracks(likesId));

    if (_accountId != account) return SyncOutcome.failed; // Cambió la cuenta a mitad.
    final complete = errors.isEmpty;
    // Sin "Me gusta" en la cuenta, la lista vacía no cuenta como algo que se descargó.
    final anyFetched = channelOk || playlists != null || subscriptions != null || (likesId != null && liked != null);
    if (!anyFetched) return _fail(errors.first);

    final now = _clock();
    final next = merge(
      _library,
      channel: channelOk ? channelResult : null,
      channelFetched: channelOk,
      playlists: playlists,
      subscriptions: subscriptions,
      syncedAt: complete ? now : null,
    );

    // Las listas que desaparecieron se llevan sus canciones guardadas.
    final removed = removedPlaylistIds(_library, next);
    try {
      if (liked != null && likesId != null) {
        final cached = CachedTracks(dedupeTracks(liked), now);
        await store.saveTracks(likesId, cached);
        _tracks[likesId] = TracksState(cached: cached);
      }
      await store.saveLibrary(next);
      await store.deleteTracks(removed);
    } catch (e) {
      return _fail(AppError(AppErrorKind.libraryUnavailable, detail: '$e'));
    }
    removed.forEach(_tracks.remove);
    _library = next;
    if (complete) return SyncOutcome.updated;
    _syncError = errors.any((e) => e.kind == AppErrorKind.quotaExceeded)
        ? errors.firstWhere((e) => e.kind == AppErrorKind.quotaExceeded)
        : const AppError(AppErrorKind.partialSync);
    return SyncOutcome.partial;
  }

  SyncOutcome _fail(AppError error) {
    debugPrint('Sincronización fallida: ${error.kind.name}');
    _syncError = error;
    return SyncOutcome.failed;
  }

  /// Une lo guardado con lo que llegó. Una parte en null no se pudo descargar
  /// y se conserva la anterior. [syncedAt] solo se actualiza si todo salió bien.
  static LibrarySnapshot merge(
    LibrarySnapshot old, {
    OwnChannel? channel,
    bool channelFetched = false,
    List<MusicPlaylist>? playlists,
    List<MusicArtist>? subscriptions,
    DateTime? syncedAt,
  }) =>
      LibrarySnapshot(
        channel: channelFetched ? channel : old.channel,
        playlists: playlists == null ? old.playlists : dedupeBy(playlists, (p) => p.playlistId),
        subscriptions: subscriptions == null ? old.subscriptions : dedupeBy(subscriptions, (s) => s.channelId),
        lastSyncedAt: syncedAt ?? old.lastSyncedAt,
      );

  /// Listas (y "Me gusta") que estaban en [old] y ya no están en [next].
  static Set<String> removedPlaylistIds(LibrarySnapshot old, LibrarySnapshot next) {
    Set<String> ids(LibrarySnapshot s) => {
          for (final p in s.playlists) p.playlistId,
          if (s.channel?.likesPlaylistId != null) s.channel!.likesPlaylistId!,
        };
    return ids(old).difference(ids(next));
  }

  /// La primera aparición de cada identificador, en orden.
  static List<T> dedupeBy<T>(Iterable<T> items, String Function(T) id) {
    final seen = <String>{};
    return [
      for (final item in items)
        if (seen.add(id(item))) item,
    ];
  }

  /// Sin entradas repetidas de la lista (el mismo video puede estar dos veces
  /// como entradas distintas; eso se respeta).
  static List<MusicTrack> dedupeTracks(Iterable<MusicTrack> tracks) => dedupeBy(tracks, (t) => t.key);

  // ---------- Canciones de una lista ----------

  TracksState tracksState(String playlistId) => _tracks[playlistId] ?? const TracksState();

  /// Muestra lo guardado de [playlist] y lo actualiza con YouTube. Las listas
  /// de la cuenta se guardan en el teléfono; las de otros canales, solo en memoria.
  Future<void> loadTracks(MusicPlaylist playlist, {bool refresh = true}) async {
    final id = playlist.playlistId;
    final store = _store;
    var current = _tracks[id];
    if (current?.loading ?? false) return;
    final persist = store != null && playlist.kind != PlaylistKind.external;
    if (current?.cached == null && persist) {
      final cached = await store.loadTracks(id);
      if (cached != null) _tracks[id] = current = TracksState(cached: cached);
    }
    if (!refresh && current?.cached != null) {
      notifyListeners();
      return;
    }
    _tracks[id] = TracksState(cached: current?.cached, loading: true);
    notifyListeners();
    final account = _accountId;
    try {
      final tracks = await _music.playlistTracks(id);
      final cached = CachedTracks(dedupeTracks(tracks), _clock());
      if (_accountId != account) return;
      _tracks[id] = TracksState(cached: cached);
      if (persist) await store.saveTracks(id, cached);
    } catch (e) {
      if (_accountId != account) return;
      _tracks[id] = TracksState(cached: current?.cached, error: AppError.from(e));
    }
    notifyListeners();
  }

  // ---------- Historial ----------

  /// Anota que sonó [track] (al principio, sin repetir).
  void recordPlayed(MusicTrack track) {
    final store = _store;
    if (store == null) return;
    _history = [
      track,
      for (final t in _history)
        if (t.videoId != track.videoId) t,
    ].take(historyLimit).toList();
    notifyListeners();
    unawaited(store.saveHistory(_history).catchError((Object e) => debugPrint('No se pudo guardar el historial: $e')));
  }
}
